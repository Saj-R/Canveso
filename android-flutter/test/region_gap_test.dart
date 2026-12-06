import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/regions.dart';

void main() {
  test(
    'hidden barrier seals a one-cell crack without modifying source line data',
    () {
      const w = 11, h = 11;
      final source = List.filled(w * h, 0);
      for (var i = 2; i <= 8; i++) {
        source[2 * w + i] =
            source[8 * w + i] = source[i * w + 2] = source[i * w + 8] = -1;
      }
      source[2 * w + 5] = 0;
      final closed = RegionMap.closeOutlineGaps(source, w, h);
      final map = RegionMap.components(closed, w, h);
      expect(source[2 * w + 5], 0);
      expect(closed[2 * w + 5], -1);
      expect(map.regionAt(5, 5), isNot(map.regionAt(0, 0)));
    },
  );
}
