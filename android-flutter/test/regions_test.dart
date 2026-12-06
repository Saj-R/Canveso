import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/regions.dart';

void main() {
  test(
    'barrier separates identical colors independently of guide visibility',
    () {
      final map = RegionMap.components([0, 0, -1, 0, 0, 0, 0, -1, 0, 0], 5, 2);
      expect(map.regions.length, 2);
      expect(map.regionAt(2, 0), isNull);
      expect(map.regionAt(0, 0), isNot(map.regionAt(4, 0)));
      expect(() => map.labels[0] = 99, throwsUnsupportedError);
    },
  );
  test('diagonal contact does not join coloring regions', () {
    expect(RegionMap.components([0, -1, -1, 0], 2, 2).regions.length, 2);
  });
  test('anchor belongs to concave component', () {
    final map = RegionMap.components([0, 0, 0, 0, -1, -1, 0, 0, 0], 3, 3);
    final r = map.regions.single;
    expect(map.regionAt(r.anchorX, r.anchorY), r.id);
    expect(r.area, 7);
  });
}
