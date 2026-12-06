import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/regions.dart';

void main() {
  test(
    'paint reaches under outline while original barriers and interiors stay intact',
    () {
      final m = RegionMap(5, 1, Int32List.fromList([0, 0, -1, 1, 1]), const []);
      final c = m.paintCoverage();
      expect(c.labels.contains(-1), false);
      expect(m.labels[2], -1);
      expect(c.labels[0], 0);
      expect(c.labels[4], 1);
      expect(m.regionAt(2, 0), null);
    },
  );
}
