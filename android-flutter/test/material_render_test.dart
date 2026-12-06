import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/artwork.dart';
import 'package:canveso/services/export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'render all six original material families and export their pixels',
    (tester) async {
      await tester.runAsync(() async {
        final catalog =
            jsonDecode(
                  await rootBundle.loadString(
                    'assets/ArtSetBrushes/CompleteCatalog.json',
                  ),
                )
                as List;
        final art = Artwork(
          id: 'material-review',
          title: 'Material review',
          width: 1024,
          height: 1024,
          stayInside: false,
          paper: 'normal',
        );
        var row = 0;
        for (final material in [
          'pencil',
          'crayon',
          'watercolor',
          'oil',
          'pastel',
          'spray',
        ]) {
          final preset = catalog.firstWhere(
            (p) => (p['material'] as String).toLowerCase() == material,
          );
          final renderer = (preset['renderers'] as List).first as Map;
          for (var pass = 0; pass < 2; pass++) {
            art.strokes.add({
              'material': material,
              'tool': 'Brush',
              'size': 70.0,
              'opacity': 1.0,
              'color': pass == 0 ? 0xff1caec2 : 0xffee658e,
              'sourceShape': renderer['shape'],
              'sourceSurface': renderer['surface'],
              'time': 1.0 + row * .1,
              'points': List.generate(
                36,
                (i) => [.12 + i / 50, .1 + row * .15 + pass * .015, .8],
              ),
            });
          }
          row++;
        }
        final bytes = await ExportService.render(art);
        expect(bytes.length, greaterThan(10000));
        await File(
          'verification/materials-six-families.png',
        ).writeAsBytes(bytes);
      });
    },
  );
}
