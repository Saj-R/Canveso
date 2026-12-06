import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/artwork.dart';

void main() {
  test(
    'layer order and settings survive reload; deletion removes only its strokes',
    () async {
      final dir = await Directory.systemTemp.createTemp('canveso-layers');
      addTearDown(() => dir.delete(recursive: true));
      final store = ArtworkStore(dir);
      final art = Artwork(id: 'layers', title: 'Layers');
      art.strokes.add({
        'layerId': 'base',
        'points': [
          [0, 0],
        ],
      });
      final top = art.addLayer();
      top.opacity = .4;
      top.locked = true;
      top.visible = false;
      art.strokes.add({
        'layerId': top.id,
        'points': [
          [1, 1],
        ],
      });
      art.reorderLayer(1, 0);
      await store.retain(art);
      final loaded = ArtworkStore(dir);
      await loaded.load();
      final a = loaded.gallery.single;
      expect(a.layers.first.id, top.id);
      expect(a.layers.first.opacity, .4);
      expect(a.layers.first.locked, isTrue);
      expect(a.layers.first.visible, isFalse);
      expect(a.deleteLayer(top.id), isTrue);
      expect(a.strokes.length, 1);
      expect(a.selectedLayerId, 'base');
      expect(a.deleteLayer('base'), isFalse);
    },
  );
}
