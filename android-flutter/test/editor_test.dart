import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/editor.dart';
import 'package:canveso/domain/artwork.dart';

void main() {
  testWidgets('finger points appear before lift and persist after lift', (
    tester,
  ) async {
    final dir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('canveso-editor'),
    );
    addTearDown(() => dir!.delete(recursive: true));
    final art = Artwork(id: 'drawing', title: 'Drawing');
    final store = ArtworkStore(dir!);
    await tester.pumpWidget(
      MaterialApp(home: DrawingEditor(artwork: art, store: store)),
    );
    final painter = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is StrokePainter,
    );
    final center = tester.getCenter(painter);
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(30, 20));
    await tester.pump();
    expect(art.strokes.length, 1);
    expect((art.strokes.single['points'] as List).length, greaterThan(1));
    await gesture.up();

    expect(store.gallery.single.id, 'drawing');
  });
}
