import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../domain/artwork.dart';
import '../editor.dart';
import '../domain/regions.dart';
import '../paint/paint_controller.dart';

class ExportService {
  static Future<ui.Image> loadImage(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  static Future<Uint8List?> outlineBytes(Artwork art) async {
    if (art.outlinePath != null) return File(art.outlinePath!).readAsBytes();
    if (art.templateId != null) {
      final data = await rootBundle.load(
        'assets/catalog/outline_${art.templateId}.png',
      );
      return data.buffer.asUint8List();
    }
    return null;
  }

  static Future<RegionMap> photoColors(Artwork art, RegionMap regions) async {
    Uint8List? bytes;
    if (art.referencePath != null) {
      bytes = await File(art.referencePath!).readAsBytes();
    } else if (art.templateId != null) {
      bytes =
          (await rootBundle.load(
            'assets/catalog/cover_${art.templateId}.png',
          )).buffer.asUint8List();
    }
    if (bytes == null) return regions;
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: regions.width,
      targetHeight: regions.height,
    );
    final image = (await codec.getNextFrame()).image;
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final result =
        rgba == null
            ? regions
            : regions.withPhotoColors(rgba.buffer.asUint8List(), art.palette);
    image.dispose();
    codec.dispose();
    return result;
  }

  static Future<Uint8List> render(
    Artwork art, {
    bool outlinesOnly = false,
    bool paper = true,
    bool lines = true,
    int? maxSide,
  }) async {
    final recorder = ui.PictureRecorder(),
        size = Size(art.width.toDouble(), art.height.toDouble());
    final canvas = Canvas(recorder);
    final scale =
        maxSide == null
            ? 1.0
            : (maxSide / (art.width > art.height ? art.width : art.height))
                .clamp(0.0, 1.0);
    canvas.scale(scale);

    canvas.drawColor(Colors.white, BlendMode.src);
    if (paper) {
      final data = await rootBundle.load(
        'assets/ArtSetPapers/paper_${art.paper}.png',
      );
      final image = await loadImage(data.buffer.asUint8List());
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        Paint()..color = Colors.white.withValues(alpha: art.paperStrength),
      );
      image.dispose();
    }
    if (!outlinesOnly && art.referenceVisible && art.referencePath != null) {
      final image = await loadImage(
        await File(art.referencePath!).readAsBytes(),
      );
      final source = Rect.fromLTWH(
        0,
        0,
        image.width.toDouble(),
        image.height.toDouble(),
      );
      final fitted = applyBoxFit(BoxFit.contain, source.size, size);
      final target = Alignment.center.inscribe(
        fitted.destination,
        Offset.zero & size,
      );
      canvas.drawImageRect(image, source, target, Paint());
      image.dispose();
    }
    final outline = await outlineBytes(art);
    RegionMap? regions;
    if (outline != null) {
      final codec = await ui.instantiateImageCodec(outline, targetWidth: 400);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data != null) {
        final rgba = data.buffer.asUint8List();
        regions = buildRegions({
          'colors': List<int>.generate(
            image.width * image.height,
            (i) => rgba[i * 4 + 3] > 32 ? -1 : 0,
          ),
          'width': image.width,
          'height': image.height,
        });
      }
      image.dispose();
      codec.dispose();
    }
    if (regions != null) regions = await photoColors(art, regions);
    PaintController? engine;
    if (!outlinesOnly) {
      final notifier = DrawingRepaint();
      engine = PaintController();
      final frame = await engine.renderOnce(art, regions);
      StrokePainter(
        art,
        notifier,
        regions: regions,
        frame: frame,
      ).paint(canvas, size);

      notifier.dispose();
    }
    final bytes = await outlineBytes(art);
    if (bytes != null && (lines || outlinesOnly)) {
      final image = await loadImage(bytes);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        Paint(),
      );
      image.dispose();
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (art.width * scale).round(),
      (art.height * scale).round(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    engine?.dispose();
    return data!.buffer.asUint8List();
  }

  static Future<Uint8List> pdf(
    List<Artwork> pages, {
    required String title,
    Artwork? cover,
    bool outlinesOnly = true,
    String paperSize = 'A4',
  }) async {
    final document = pw.Document(title: title, creator: 'Canveso');
    final items = [if (cover != null) cover, ...pages];
    for (var i = 0; i < items.length; i++) {
      final art = items[i];
      final bytes = await render(
        art,
        outlinesOnly: cover != null && i == 0 ? false : outlinesOnly,
        paper: !outlinesOnly,
      );
      var format =
          paperSize == 'Letter' ? PdfPageFormat.letter : PdfPageFormat.a4;
      if (art.width > art.height) format = format.landscape;
      document.addPage(
        pw.Page(
          pageFormat: format,
          margin: const pw.EdgeInsets.all(20),
          build:
              (_) => pw.Center(
                child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain),
              ),
        ),
      );
    }
    return document.save();
  }

  static Future<void> share(
    Uint8List bytes, {
    required String name,
    required bool isPdf,
    Rect? origin,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            mimeType: isPdf ? 'application/pdf' : 'image/png',
            name: '$name.${isPdf ? 'pdf' : 'png'}',
          ),
        ],
        fileNameOverrides: ['$name.${isPdf ? 'pdf' : 'png'}'],
        sharePositionOrigin: origin ?? const Rect.fromLTWH(1, 1, 100, 100),
      ),
    );
  }

  static Future<void> printPdf(Uint8List bytes, String name) =>
      Printing.layoutPdf(onLayout: (_) async => bytes, name: name).then((_) {});
}
