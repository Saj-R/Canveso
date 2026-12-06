import 'dart:typed_data';

/// Four-connected component map ported from iOS Regions.swift. Displaying or
/// hiding guide lines never changes these immutable coloring barriers.
class ColoringRegion {
  final int id, colorIndex, anchorX, anchorY, area;
  const ColoringRegion(
    this.id,
    this.colorIndex,
    this.anchorX,
    this.anchorY,
    this.area,
  );
}

class RegionMap {
  final int width, height;
  final Int32List labels;
  final List<ColoringRegion> regions;
  RegionMap(
    this.width,
    this.height,
    Int32List labels,
    List<ColoringRegion> regions,
  ) : labels = labels.asUnmodifiableView(),
      regions = List.unmodifiable(regions);
  int? regionAt(int x, int y) {
    if (x < 0 || y < 0 || x >= width || y >= height) return null;
    final id = labels[y * width + x];
    return id < 0 ? null : id;
  }

  RegionMap paintCoverage() {
    final owned = Int32List.fromList(labels), queue = <int>[];
    for (var p = 0; p < labels.length; p++) {
      if (labels[p] < 0) continue;
      final x = p % width, y = p ~/ width;
      if ((x > 0 && labels[p - 1] < 0) ||
          (x + 1 < width && labels[p + 1] < 0) ||
          (y > 0 && labels[p - width] < 0) ||
          (y + 1 < height && labels[p + width] < 0)) {
        queue.add(p);
      }
    }
    for (var head = 0; head < queue.length; head++) {
      final p = queue[head], x = p % width, y = p ~/ width;
      for (final n in [
        if (x > 0) p - 1,
        if (x + 1 < width) p + 1,
        if (y > 0) p - width,
        if (y + 1 < height) p + width,
      ]) {
        if (owned[n] < 0) {
          owned[n] = owned[p];
          queue.add(n);
        }
      }
    }
    return RegionMap(width, height, owned, regions);
  }

  RegionMap withPhotoColors(Uint8List rgba, List<int> palette) {
    if (palette.isEmpty || rgba.length != width * height * 4) return this;
    final sums = List.generate(regions.length, (_) => [0.0, 0.0, 0.0, 0.0]);
    for (var i = 0; i < labels.length; i++) {
      final id = labels[i];
      if (id < 0) continue;
      final sum = sums[id];
      for (var c = 0; c < 3; c++) {
        sum[c] += rgba[i * 4 + c];
      }
      sum[3]++;
    }
    return RegionMap(
      width,
      height,
      labels,
      regions.map((region) {
        final sum = sums[region.id];
        var selected = 0, best = double.infinity;
        for (var p = 0; p < palette.length; p++) {
          final color = palette[p];
          var distance = 0.0;
          for (var c = 0; c < 3; c++) {
            final value = (color >> ((2 - c) * 8)) & 255;
            final delta = sum[c] / sum[3] - value;
            distance += delta * delta;
          }
          if (distance < best) {
            best = distance;
            selected = p;
          }
        }
        return ColoringRegion(
          region.id,
          selected,
          region.anchorX,
          region.anchorY,
          region.area,
        );
      }).toList(),
    );
  }

  /// Exact 3x3 dilation/erosion closing used by iOS RegionBuilder.
  /// It repairs tiny breaks in the hidden barrier, never the visible guide.
  static List<int> closeOutlineGaps(List<int> colors, int width, int height) {
    if (colors.length != width * height || width < 3 || height < 3) {
      return colors;
    }
    final expanded = Uint8List(colors.length);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        for (var yy = y - 1; yy <= y + 1; yy++) {
          for (var xx = x - 1; xx <= x + 1; xx++) {
            if (xx >= 0 &&
                xx < width &&
                yy >= 0 &&
                yy < height &&
                colors[yy * width + xx] < 0) {
              expanded[y * width + x] = 1;
            }
          }
        }
      }
    }
    final result = List<int>.of(colors);
    for (var y = 1; y < height - 1; y++) {
      for (var x = 1; x < width - 1; x++) {
        var ink = true;
        for (var yy = y - 1; yy <= y + 1; yy++) {
          for (var xx = x - 1; xx <= x + 1; xx++) {
            if (expanded[yy * width + xx] == 0) ink = false;
          }
        }
        if (ink) result[y * width + x] = -1;
      }
    }
    return result;
  }

  static RegionMap components(List<int> colors, int width, int height) {
    if (width <= 0 || height <= 0 || colors.length != width * height) {
      return RegionMap(0, 0, Int32List(0), []);
    }
    final labels = Int32List(colors.length)..fillRange(0, colors.length, -1);
    final regions = <ColoringRegion>[];
    Iterable<int> neighbors(int p) sync* {
      if (p % width > 0) yield p - 1;
      if (p % width + 1 < width) yield p + 1;
      if (p >= width) yield p - width;
      if (p + width < colors.length) yield p + width;
    }

    for (var seed = 0; seed < colors.length; seed++) {
      if (labels[seed] >= 0 || colors[seed] < 0) continue;
      final id = regions.length, color = colors[seed];
      final queue = <int>[seed];
      labels[seed] = id;
      for (var head = 0; head < queue.length; head++) {
        for (final n in neighbors(queue[head])) {
          if (labels[n] < 0 && colors[n] == color) {
            labels[n] = id;
            queue.add(n);
          }
        }
      }
      final distances = <int, int>{}, frontier = <int>[];
      for (final p in queue) {
        if (p % width == 0 ||
            p % width == width - 1 ||
            p ~/ width == 0 ||
            p ~/ width == height - 1 ||
            neighbors(p).any((n) => labels[n] != id)) {
          distances[p] = 0;
          frontier.add(p);
        }
      }
      var anchor = seed;
      for (var head = 0; head < frontier.length; head++) {
        final p = frontier[head];
        anchor = p;
        for (final n in neighbors(p)) {
          if (labels[n] == id && !distances.containsKey(n)) {
            distances[n] = distances[p]! + 1;
            frontier.add(n);
          }
        }
      }
      regions.add(
        ColoringRegion(
          id,
          color,
          anchor % width,
          anchor ~/ width,
          queue.length,
        ),
      );
    }
    return RegionMap(width, height, labels, regions);
  }
}
