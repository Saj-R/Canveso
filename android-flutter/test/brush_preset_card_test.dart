import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:canveso/widgets/brush_preset_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('brush cards fit narrow panels and keep selection interactive', (
    tester,
  ) async {
    final catalog =
        jsonDecode(
              (await tester.runAsync(
                () => rootBundle.loadString(
                  'assets/ArtSetBrushes/CompleteCatalog.json',
                ),
              ))!,
            )
            as List;
    const families = [
      'pencil',
      'crayon',
      'watercolor',
      'oil',
      'pastel',
      'spray',
    ];
    final presets =
        families
            .map(
              (f) => catalog.firstWhere(
                (p) => (p['material'] as String).toLowerCase() == f,
              ),
            )
            .toList();
    var taps = 0;
    final key = GlobalKey();
    tester.view.physicalSize = const Size(720, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      final font = FontLoader('CanvesoRounded')..addFont(
        File(
          'assets/fonts/Nunito-700.ttf',
        ).readAsBytes().then(ByteData.sublistView),
      );
      await font.load();
      final icons = FontLoader('MaterialIcons')..addFont(
        File(
          '/Users/sajaalramlawi/development/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytes().then(ByteData.sublistView),
      );
      await icons.load();
    });
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'CanvesoRounded'),
        home: RepaintBoundary(
          key: key,
          child: Scaffold(
            backgroundColor: const Color(0xfffff7eb),
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: Wrap(
                spacing: 20,
                runSpacing: 10,
                children: List.generate(
                  6,
                  (i) => SizedBox(
                    width: 320,
                    child: BrushPresetCard(
                      name: presets[i]['name'] as String,
                      material: families[i],
                      catalogIndex: catalog.indexOf(presets[i]),
                      selected: i == 3,
                      onTap: () => taps++,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      for (var i = 0; i < 6; i++) {
        await precacheImage(
          AssetImage(
            'assets/brush_previews/preview_${catalog.indexOf(presets[i])}.png',
          ),
          tester.element(find.byType(Scaffold)),
        );
        await precacheImage(
          AssetImage('assets/catalog/brush_${families[i]}.png'),
          tester.element(find.byType(Scaffold)),
        );
      }
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(presets[3]['name'] as String));
    expect(taps, 1);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject()
              as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        'verification/brush-cards-review.png',
      ).writeAsBytes(data!.buffer.asUint8List());
      image.dispose();
    });
    expect(find.byType(ColorFiltered), findsNWidgets(6));
    expect(find.byType(Image), findsNWidgets(6)); // Texture only, no tool tile.
    final originalFilter =
        tester
            .widget<ColorFiltered>(find.byType(ColorFiltered).first)
            .colorFilter;
    // Also check wrapping in the narrowest editor sidebar with long names.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 210,
              child: BrushPresetCard(
                name: 'Colour Pencil Sharp — Long Brush Name',
                material: 'pencil',
                previewColor: Colors.green,
                catalogIndex: catalog.indexOf(presets.first),
                selected: true,
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester
          .widget<ColorFiltered>(find.byType(ColorFiltered).first)
          .colorFilter,
      isNot(originalFilter),
    );
  });
}
