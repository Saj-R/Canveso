import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/artwork.dart';

void main() {
  test(
    'copies retain original outline source but never replace Home progress',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'canveso-identities',
      );
      try {
        final store = ArtworkStore(directory);
        final original = store.openTemplate(1, 'Flower Fox');
        original.strokes.add({
          'points': [
            [.1, .1],
          ],
          'color': 0xffff0000,
          'size': 8.0,
        });
        await store.retain(original);
        final copy = await store.duplicate(original);
        expect(copy.templateId, 1);
        expect(copy.homeTemplate, isFalse);
        expect(store.openTemplate(1, 'Flower Fox').id, original.id);
        await store.deleteArtwork(original.id);
        final fresh = store.openTemplate(1, 'Flower Fox');
        expect(fresh.id, isNot(copy.id));
        expect(fresh.isDraft, isTrue);
        final reloaded = ArtworkStore(directory);
        await reloaded.load();
        expect(reloaded.documents[copy.id]!.templateId, 1);
        expect(reloaded.documents[copy.id]!.homeTemplate, isFalse);
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );
}
