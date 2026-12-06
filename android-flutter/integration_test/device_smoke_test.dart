import 'dart:io';
import 'package:canveso/main.dart';
import 'package:canveso/editor.dart';
import 'package:canveso/paint/canvas_viewport.dart';
import 'package:canveso/domain/artwork.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final platform = Platform.isIOS ? 'ios' : 'android';
  testWidgets('device renders live paint and reloads its saved document', (
    tester,
  ) async {
    await tester.pumpWidget(const CanvesoApp());
    await tester.pumpAndSettle();
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    await tester.pump();
    await binding.takeScreenshot('$platform-home');
    final directory = await Directory.systemTemp.createTemp(
      'canveso-device-check',
    );
    final store = ArtworkStore(directory);
    final art = Artwork(id: 'device-smoke', title: 'Device Drawing Check');
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'CanvesoRounded'),
        home: DrawingEditor(artwork: art, store: store),
      ),
    );
    await tester.pumpAndSettle();
    final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is StrokePainter,
    );
    final start = tester.getCenter(canvas) - const Offset(70, 30);
    final gesture = await tester.startGesture(start);
    for (var i = 1; i <= 24; i++) {
      await gesture.moveTo(start + Offset(i * 5, (i % 6) * 4));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect((art.strokes.single['points'] as List).length, greaterThan(20));
    await binding.takeScreenshot('$platform-stroke-before-lift');
    await gesture.up();
    await tester.pumpAndSettle();
    await store.flush();
    final painter =
        tester.widget<CustomPaint>(canvas).painter! as StrokePainter;
    // Real worker image must reach the painter, not only a temporary vector tail.
    for (var attempt = 0; attempt < 100 && painter.frame == null; attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(painter.frame, isNotNull);
    await binding.takeScreenshot('$platform-stroke-completed');
    final reload = ArtworkStore(directory);
    await reload.load();
    expect(reload.gallery.single.id, art.id);
    expect(
      reload.gallery.single.strokes.single['points'],
      art.strokes.single['points'],
    );
    for (final family in ['Crayon', 'Watercolor', 'Oil', 'Pastel', 'Spray']) {
      if (find.text(family).evaluate().isEmpty) {
        await tester.tap(find.text('Brush').first);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text(family).first);
      await tester.tap(find.text(family).first);
      await tester.pumpAndSettle();
      if (find.byType(BottomSheet).evaluate().isNotEmpty) {
        Navigator.of(tester.element(find.byType(BottomSheet))).pop();
        await tester.pumpAndSettle();
      }
      final position =
          tester.getCenter(canvas) + Offset(-60, (art.strokes.length - 1) * 22);
      final line = await tester.startGesture(position);
      for (var point = 1; point <= 20; point++) {
        await line.moveTo(position + Offset(point * 6, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await line.up();
      await tester.pumpAndSettle();
      expect(art.strokes.last['material'], family.toLowerCase());
      final materialPainter =
          tester.widget<CustomPaint>(canvas).painter! as StrokePainter;
      for (var attempt = 0; attempt < 120; attempt++) {
        final counts = materialPainter.frame?.pointCounts;
        if (counts != null &&
            counts.length == art.strokes.length &&
            counts.last == (art.strokes.last['points'] as List).length) {
          break;
        }
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(materialPainter.frame?.pointCounts.length, art.strokes.length);
    }
    await binding.takeScreenshot('$platform-six-families');
    final viewport = tester.widget<CanvasViewport>(find.byType(CanvasViewport));
    final originalMatrix = viewport.controller.value.clone();
    final pivot = tester.getCenter(canvas);
    final first = await tester.startGesture(
      pivot - const Offset(25, 0),
      pointer: 42,
    );
    final second = await tester.startGesture(
      pivot + const Offset(25, 0),
      pointer: 43,
    );
    await first.moveTo(pivot - const Offset(45, 20));
    await second.moveTo(pivot + const Offset(45, 20));
    await tester.pump();
    expect(viewport.controller.value, isNot(originalMatrix));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    await binding.takeScreenshot('$platform-transformed-canvas');
    final count = art.strokes.length;
    final tap1 = await tester.startGesture(
      pivot - const Offset(15, 0),
      pointer: 44,
    );
    final tap2 = await tester.startGesture(
      pivot + const Offset(15, 0),
      pointer: 45,
    );
    await tap1.up();
    await tap2.up();
    await tester.pumpAndSettle();
    expect(art.strokes.length, count - 1);
    await store.flush();

    const storage = FlutterSecureStorage();
    final checkKey =
        'canveso-verification-${DateTime.now().microsecondsSinceEpoch}';
    try {
      await storage.write(key: checkKey, value: 'synthetic-local-check');
      expect(await storage.read(key: checkKey), 'synthetic-local-check');
    } finally {
      await storage.delete(key: checkKey);
    }
    expect(await storage.read(key: checkKey), isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await directory.delete(recursive: true);
  });
}
