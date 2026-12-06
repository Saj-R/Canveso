import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/artwork.dart';
import 'package:canveso/paint/paint_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'selected materials retain visible pigment after worker completes',
    (tester) async {
      await tester.runAsync(() async {
        final catalog =
            jsonDecode(
                  await rootBundle.loadString(
                    'assets/ArtSetBrushes/CompleteCatalog.json',
                  ),
                )
                as List;
        for (final name in [
          'Wax Crayon',
          'Big Pastel',
          'Oil Paint',
          'Big Wash',
        ]) {
          final preset = catalog.firstWhere((p) => p['name'] == name);
          final renderer = (preset['renderers'] as List).first;
          final art = Artwork(
            id: name,
            title: name,
            width: 1600,
            height: 1200,
            strokes: [
              {
                'layerId': 'base',
                'tool': 'Brush',
                'material': (preset['material'] as String).toLowerCase(),
                'size': 70.0,
                'opacity': 1.0,
                'color': 0xffff7800,
                'sourceShape': renderer['shape'],
                'sourceSurface': renderer['surface'],
                'points': [
                  [.2, .5, .65],
                  [.8, .5, .65],
                ],
              },
            ],
          );
          final engine = PaintController();
          final frame = await engine.renderOnce(art, null);
          final data = await frame.layers['base']!.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          var visible = 0;
          for (var i = 3; i < data!.lengthInBytes; i += 4) {
            if (data.getUint8(i) > 30) visible++;
          }
          expect(visible, greaterThan(500), reason: name);
          engine.dispose();
        }
      });
    },
  );
}
