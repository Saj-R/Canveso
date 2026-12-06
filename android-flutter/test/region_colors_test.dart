import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/domain/regions.dart';

void main() {
  test('numbers match reference palette, not arbitrary region order', () {
    final regions = RegionMap.components([0, -1, 0], 3, 1).withPhotoColors(
      Uint8List.fromList([0, 0, 255, 255, 0, 0, 0, 255, 255, 0, 0, 255]),
      [0xffff0000, 0xff0000ff],
    );
    expect(regions.regions.map((r) => r.colorIndex), [1, 0]);
    expect(regions.regionAt(1, 0), isNull);
  });
}
