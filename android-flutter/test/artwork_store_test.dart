import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/artwork.dart';

void main() {
  test('viewing does not save; editing resumes one stable document', () async {
    final dir = await Directory.systemTemp.createTemp('canveso-store');
    addTearDown(() => dir.delete(recursive: true));
    final store = ArtworkStore(dir);
    final draft = store.openTemplate(1, 'Flower Fox');
    expect(store.gallery, isEmpty);
    draft.strokes.add({
      'points': [
        [1, 2],
        [3, 4],
      ],
    });
    await store.retain(draft);
    final resumed = store.openTemplate(1, 'Flower Fox');
    expect(resumed.id, draft.id);
    await store.retain(resumed);
    final reloaded = ArtworkStore(dir);
    await reloaded.load();
    expect(reloaded.gallery.length, 1);
    expect(reloaded.gallery.single.strokes.length, 1);
  });
  test('conversion survives without painting', () async {
    final dir = await Directory.systemTemp.createTemp('canveso-photo');
    addTearDown(() => dir.delete(recursive: true));
    final store = ArtworkStore(dir);
    await store.retain(Artwork(id: 'photo', title: 'Photo'));
    await store.load();
    expect(store.gallery.single.id, 'photo');
  });
}
