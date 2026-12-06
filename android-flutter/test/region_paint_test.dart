import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/artwork.dart';
import 'package:canveso/domain/regions.dart';
import 'package:canveso/editor.dart';

void main() {
  test(
    'stroke clips to region and is unaffected by outline visibility',
    () async {
      final art = Artwork(
        id: 'clip',
        title: 'Clip',
        strokes: [
          {
            'color': Colors.red.toARGB32(),
            'size': 20.0,
            'region': 0,
            'points': [
              [0.0, .5],
              [1.0, .5],
            ],
          },
        ],
      );
      final regions = RegionMap.components([0, 0, -1, 0, 0], 5, 1);
      Future<List<int>> pixels() async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawColor(Colors.white, BlendMode.src);
        StrokePainter(
          art,
          DrawingRepaint(),
          regions: regions,
        ).paint(canvas, const Size(100, 20));
        final picture = recorder.endRecording();
        final image = await picture.toImage(100, 20);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final result = data!.buffer.asUint8List().toList();
        image.dispose();
        picture.dispose();
        return result;
      }

      final before = await pixels();
      art.outlineVisible = false;
      final after = await pixels();
      expect(after, before);
      expect(before[(10 * 100 + 10) * 4 + 1], 67);
      expect(before[(10 * 100 + 80) * 4 + 1], 255);
    },
  );
}
