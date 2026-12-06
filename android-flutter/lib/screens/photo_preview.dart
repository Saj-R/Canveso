import 'dart:typed_data';
import 'package:flutter/material.dart';

class PhotoPreview extends StatefulWidget {
  final Uint8List bytes;
  final Rect crop;
  final bool cropping;
  final ValueChanged<Rect> onCrop;
  const PhotoPreview({
    super.key,
    required this.bytes,
    required this.crop,
    required this.cropping,
    required this.onCrop,
  });
  @override
  State<PhotoPreview> createState() => _PhotoPreviewState();
}

class _PhotoPreviewState extends State<PhotoPreview> {
  ImageStream? stream;
  ImageStreamListener? listener;
  Size imageSize = const Size(1, 1);
  void resolve() {
    if (listener != null) stream?.removeListener(listener!);
    stream = MemoryImage(widget.bytes).resolve(ImageConfiguration.empty);
    listener = ImageStreamListener((info, _) {
      if (mounted) {
        setState(
          () =>
              imageSize = Size(
                info.image.width.toDouble(),
                info.image.height.toDouble(),
              ),
        );
      }
    });
    stream!.addListener(listener!);
  }

  @override
  void initState() {
    super.initState();
    resolve();
  }

  @override
  void didUpdateWidget(covariant PhotoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) resolve();
  }

  @override
  void dispose() {
    if (listener != null) stream?.removeListener(listener!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, bounds) {
      final destination =
          applyBoxFit(BoxFit.contain, imageSize, bounds.biggest).destination;
      final imageRect = Alignment.center.inscribe(
        destination,
        Offset.zero & bounds.biggest,
      );
      final selected = Rect.fromLTRB(
        imageRect.left + widget.crop.left * imageRect.width,
        imageRect.top + widget.crop.top * imageRect.height,
        imageRect.left + widget.crop.right * imageRect.width,
        imageRect.top + widget.crop.bottom * imageRect.height,
      );
      return Stack(
        children: [
          Positioned.fill(
            child: Image.memory(
              widget.bytes,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          ),
          if (widget.cropping) ...[
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _CropOverlay(imageRect, selected)),
              ),
            ),
            for (var corner = 0; corner < 4; corner++)
              Positioned(
                left: (corner % 2 == 0 ? selected.left : selected.right) - 18,
                top: (corner < 2 ? selected.top : selected.bottom) - 18,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (event) {
                    final dx = event.delta.dx / imageRect.width,
                        dy = event.delta.dy / imageRect.height;
                    final r = widget.crop;
                    widget.onCrop(
                      Rect.fromLTRB(
                        corner % 2 == 0
                            ? (r.left + dx).clamp(0, r.right - .1)
                            : r.left,
                        corner < 2
                            ? (r.top + dy).clamp(0, r.bottom - .1)
                            : r.top,
                        corner % 2 == 1
                            ? (r.right + dx).clamp(r.left + .1, 1)
                            : r.right,
                        corner >= 2
                            ? (r.bottom + dy).clamp(r.top + .1, 1)
                            : r.bottom,
                      ),
                    );
                  },
                  child: const SizedBox(
                    width: 36,
                    height: 36,
                    child: Center(
                      child: Icon(
                        Icons.crop_free,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      );
    },
  );
}

class _CropOverlay extends CustomPainter {
  final Rect photo, selected;
  _CropOverlay(this.photo, this.selected);
  @override
  void paint(Canvas canvas, Size size) {
    final path =
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(photo)
          ..addRect(selected);
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: .4));
    canvas.drawRect(
      selected,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _CropOverlay old) =>
      old.photo != photo || old.selected != selected;
}
