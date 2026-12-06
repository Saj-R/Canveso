import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/artwork.dart';
import 'package:canveso/editor.dart';

void main() {
  testWidgets('oil menu has five reachable presets in tall sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(392, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('brush-menu');
    addTearDown(() => dir.deleteSync(recursive: true));
    await tester.runAsync(() async {
      final font = FontLoader('Nunito')..addFont(
        File(
          'assets/fonts/Nunito-400.ttf',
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
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Nunito'),
          home: DrawingEditor(
            artwork: Artwork(id: 'menu', title: 'Menu'),
            store: ArtworkStore(dir),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Brush').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oil'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (final widget in tester.widgetList<Image>(find.byType(Image))) {
        await precacheImage(
          widget.image,
          tester.element(find.byType(DrawingEditor)),
        );
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('Oil Paint'), findsOneWidget);
    expect(find.text('Oil Paint Flat'), findsOneWidget);
    expect(find.text('Oil Paint Lumpy'), findsOneWidget);
    expect(find.text('Big Oil'), findsOneWidget);
    expect(find.text('Palette Knife'), findsOneWidget);
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        'verification/phone-oil-menu.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await tester.ensureVisible(find.text('Palette Knife'));
    await tester.tap(find.text('Palette Knife'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
