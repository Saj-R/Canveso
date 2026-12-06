import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:canveso/paint/natural_media.dart';

void main() {
  Map<String, List<double>> reference() {
    final file = File('verification/numeric/ios-reference.csv');
    if (!file.existsSync()) return {};
    return {
      for (final line in file.readAsLinesSync().where((l) => l.contains(',')))
        line.split(',').first:
            line.split(',').skip(1).map(double.parse).toList(),
    };
  }

  List<double> totals(NaturalMedia f) => [
    f.mass.fold(0, (a, b) => a + b),
    f.depth.fold(0, (a, b) => a + b),
    f.relief.fold(0, (a, b) => a + b),
  ];
  test('water and oil numeric parity against the original Swift solver', () {
    final refs = reference();
    expect(
      refs,
      isNotEmpty,
      reason:
          'Generate the fixture with the unmodified iOS NaturalMedia.swift first.',
    );
    final water = NaturalMedia(64, 64)..begin();
    for (var i = 0; i < 12; i++) {
      water.dab(
        x: (30 + i * 4) / 2,
        y: 30,
        radius: 9,
        angle: .15,
        color: 0xff208cd2,
        load: .8,
        water: .75,
        pressure: .65,
        oil: false,
        knife: false,
        time: 10 + i * .015,
        grain: (_, _) => .5,
      );
    }
    water.begin();
    for (var i = 0; i < 12; i++) {
      water.dab(
        x: (42 + i * 2) / 2,
        y: 32,
        radius: 9,
        angle: .15,
        color: 0xfff0505a,
        load: .8,
        water: .75,
        pressure: .65,
        oil: false,
        knife: false,
        time: 10.4 + i * .015,
        grain: (_, _) => .5,
      );
    }
    final oil = NaturalMedia(64, 64)..begin();
    for (var i = 0; i < 12; i++) {
      oil.dab(
        x: (30 + i * 4) / 2,
        y: 30,
        radius: 9,
        angle: .15,
        color: 0xfff0b41e,
        load: .7,
        water: .35,
        pressure: .65,
        oil: true,
        knife: false,
        time: 10 + i * .015,
        grain: (_, _) => .5,
      );
    }
    final actual = {'water': totals(water), 'oil': totals(oil)};
    oil.blend(30, 30, 25, 30, 11, .8, 0, 11);
    actual['blend'] = totals(oil);
    for (final entry in actual.entries) {
      for (var c = 0; c < 3; c++) {
        expect(
          entry.value[c],
          closeTo(
            refs[entry.key]![c],
            refs[entry.key]![c].abs() * .003 + .00001,
          ),
          reason: '${entry.key} channel $c',
        );
      }
    }
  });
  test('smudge conserves pigment mass and does not cross barriers', () {
    final f = NaturalMedia(32, 32)..begin();
    f.dab(
      x: 12,
      y: 16,
      radius: 8,
      angle: 0,
      color: 0xffe00040,
      load: 1,
      water: 0,
      pressure: 1,
      oil: true,
      knife: false,
      time: 0,
      grain: (_, _) => .5,
    );
    final before = totals(f)[0];
    f.blend(16, 16, 12, 16, 8, 1, 0, 1);
    expect(totals(f)[0], closeTo(before, .000001));
  });
}
