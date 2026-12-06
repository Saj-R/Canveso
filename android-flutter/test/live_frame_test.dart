import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/artwork.dart';
import 'package:canveso/editor.dart';
import 'package:canveso/paint/paint_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<ui.Image> swatch(Color color) async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(color, BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(8, 8);
    picture.dispose();
    return image;
  }

  test(
    'the existing canvas painter reads new material frames without rebuilding its widget',
    () async {
      final red = await swatch(Colors.red), blue = await swatch(Colors.blue);
      final engine = PaintController(), repaint = DrawingRepaint();
      final painter = StrokePainter(
        Artwork(id: 'frame', title: 'Frame'),
        repaint,
        controller: engine,
      );
      engine.frame = PaintFrame({'base': red}, []);
      Future<int> channel(int offset) async {
        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), const Size(8, 8));
        final picture = recorder.endRecording();
        final image = await picture.toImage(8, 8);
        final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final value = rgba!.getUint8((4 * 8 + 4) * 4 + offset);
        image.dispose();
        picture.dispose();
        return value;
      }

      expect(await channel(0), greaterThan(200));
      engine.frame = PaintFrame({'base': blue}, []);
      repaint.markDirty();
      expect(await channel(2), greaterThan(200));
      expect(await channel(0), lessThan(100));
      red.dispose();
      engine.dispose();
      repaint.dispose();
    },
  );
}
