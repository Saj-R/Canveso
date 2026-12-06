import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/artwork.dart';
import 'package:canveso/paint/paint_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('appending touch points preserves committed pigment', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final art = Artwork(
        id: 'increment',
        title: 'Increment',
        width: 512,
        height: 512,
        strokes: [
          {
            'layerId': 'base',
            'tool': 'Brush',
            'material': 'crayon',
            'size': 35.0,
            'opacity': 1.0,
            'color': 0xffff7800,
            'points': [
              [.2, .5, .65],
              [.4, .5, .65],
            ],
          },
        ],
      );
      final engine = PaintController();
      await engine.renderOnce(art, null);
      (art.strokes[0]['points'] as List).add([.7, .5, .65]);
      final growing = await engine.renderOnce(art, null);
      final a =
          (await growing.layers['base']!.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
      final fresh = PaintController();
      final complete = await fresh.renderOnce(art, null);
      final b =
          (await complete.layers['base']!.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
      expect(a, b);
      engine.dispose();
      fresh.dispose();
    });
  });
}
