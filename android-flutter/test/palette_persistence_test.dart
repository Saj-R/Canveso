import 'dart:io';
import 'package:canveso/domain/artwork.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saved photo colors survive restart independently of the artwork', () async {
    final directory = await Directory.systemTemp.createTemp('canveso-palettes');
    try {
      final store = ArtworkStore(directory);
      final colors = [0xffff0000, 0xff0033ff];
      await store.savePalette('Lake Colors', colors);
      colors[0] = 0xff000000;
      final reloaded = ArtworkStore(directory);
      await reloaded.load();
      expect(reloaded.palettes.single.name, 'Lake Colors');
      expect(reloaded.palettes.single.colors, [0xffff0000, 0xff0033ff]);
      expect(reloaded.gallery, isEmpty);
      await reloaded.deletePalette(reloaded.palettes.single.id);
      final empty = ArtworkStore(directory);
      await empty.load();
      expect(empty.palettes, isEmpty);
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
