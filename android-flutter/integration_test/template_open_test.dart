import 'dart:io';
import 'package:canveso/domain/artwork.dart';
import 'package:canveso/editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('ready-made outlines open repeatedly without a raster crash', (
    tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp(
      'canveso-template-check',
    );
    final store = ArtworkStore(directory);
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    for (final entry
        in {
          1: 'Flower Fox',
          0: 'Mountain Lake',
          4: 'Tropical Parrot',
        }.entries) {
      final art = store.openTemplate(
        entry.key,
        entry.value,
        detailed: entry.key != 1,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: DrawingEditor(
            key: ValueKey(entry.key),
            artwork: art,
            store: store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(DrawingEditor), findsOneWidget);
      expect(tester.takeException(), isNull);
      await binding.takeScreenshot('android-template-${entry.key}');
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await store.flush();
    await directory.delete(recursive: true);
  });
}
