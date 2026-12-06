import 'dart:isolate';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'natural_media.dart';

/// Long-lived paint worker. Rendering never blocks the Flutter input isolate.
/// Source masks and paper maps are uploaded once, not once per pointer sample.
void paintWorker(SendPort ready) {
  final receive = ReceivePort();
  ready.send(receive.sendPort);
  final fields = <String, NaturalMedia>{};
  final masks = <String, Float64List>{};
  var width = 1, height = 1;
  List<String> previous = [];
  List<Map> previousStrokes = [];
  Map<String, NaturalMedia> checkpoint = {};
  Int32List? labels;
  Float64List? paper;
  var strength = .5;
  NaturalMedia layer(String id) =>
      fields.putIfAbsent(id, () => NaturalMedia(width, height));
  double coverage(Float64List values, double u, double v) {
    final x = (u + 1) * 63.5, y = (v + 1) * 63.5;
    if (x < 0 || y < 0 || x >= 127 || y >= 127) return 0;
    final ix = x.floor(), iy = y.floor(), fx = x - ix, fy = y - iy;
    return (values[iy * 128 + ix] * (1 - fx) + values[iy * 128 + ix + 1] * fx) *
            (1 - fy) +
        (values[(iy + 1) * 128 + ix] * (1 - fx) +
                values[(iy + 1) * 128 + ix + 1] * fx) *
            fy;
  }

  void paintStroke(
    Map<String, dynamic> stroke, {
    int from = 0,
    bool resume = false,
  }) {
    final f = layer(stroke['layerId'] as String? ?? 'base');
    f.labels = labels;
    f.region = stroke['region'] as int?;
    if (!resume) f.begin();
    final material = stroke['material'] as String? ?? 'pencil',
        tool = stroke['tool'] as String? ?? 'Brush';
    final points = stroke['points'] as List;
    if (points.isEmpty) return;
    final opacity = (stroke['opacity'] as num? ?? 1).toDouble(),
        color = stroke['color'] as int;
    final nib =
        (stroke['size'] as num).toDouble() *
        width /
        (stroke['documentWidth'] as num? ?? 1600) *
        .5;
    final mask = masks[stroke['sourceShape']],
        surface = masks[stroke['sourceSurface']];
    final wetness = (stroke['water'] as num? ?? .7).toDouble(),
        load = (stroke['load'] as num? ?? .7).toDouble();
    var px = (points[from][0] as num) * width,
        py = (points[from][1] as num) * height,
        time = (stroke['time'] as num? ?? 1).toDouble();
    void dab(double x, double y, double angle, double pressure) {
      final radius = math.max(
        material == 'pencil' ? 1.0 : .6,
        nib * (.3 + pressure * .7),
      );
      if (tool == 'Smudge') {
        f.blend(
          x,
          y,
          px.toDouble(),
          py.toDouble(),
          radius,
          opacity,
          wetness,
          time,
        );
        return;
      }
      if (tool == 'Fill') {
        final region = f.region;
        if (region == null || labels == null) return;
        for (var i = 0; i < f.mass.length; i++) {
          if (labels![i] != region) continue;
          f.red[i] = f.absorption(((color >> 16) & 255) / 255);
          f.green[i] = f.absorption(((color >> 8) & 255) / 255);
          f.blue[i] = f.absorption((color & 255) / 255);
          f.mass[i] = 1;
          f.depth[i] = -math.log(math.max(.00001, 1 - opacity));
        }
        return;
      }
      if ((material == 'watercolor' || material == 'oil') && tool != 'Eraser') {
        f.dab(
          x: x,
          y: y,
          radius: radius,
          angle: angle,
          color: color,
          load: (material == 'oil' ? load : .95) * opacity,
          water: material == 'oil' ? 0.35 : wetness,
          pressure: pressure,
          oil: material == 'oil',
          knife: (stroke['variant'] as String? ?? '').toLowerCase().contains(
            'knife',
          ),
          time: time,
          grain: (x, y) {
            final i = (y.floor() & 127) * 128 + (x.floor() & 127);
            return (paper?[i] ?? 0.5) *
                (surface == null ? 1 : .65 + surface[i] * .35);
          },
          shape: mask == null ? null : (u, v) => coverage(mask, u, v),
        );
        return;
      }
      final reach = radius * (material == 'spray' ? 1.6 : 1),
          x0 = math.max(0, (x - reach).floor()),
          x1 = math.min(width - 1, (x + reach).ceil()),
          y0 = math.max(0, (y - reach).floor()),
          y1 = math.min(height - 1, (y + reach).ceil());
      final absorb = [
        f.absorption(((color >> 16) & 255) / 255),
        f.absorption(((color >> 8) & 255) / 255),
        f.absorption((color & 255) / 255),
      ];
      final ca = math.cos(angle), sa = math.sin(angle);
      for (var yy = y0; yy <= y1; yy++) {
        for (var xx = x0; xx <= x1; xx++) {
          final i = yy * width + xx;
          if (!f.allowed(i)) continue;
          final dx = (xx - x) / radius,
              dy = (yy - y) / radius,
              u = dx * ca + dy * sa,
              v = -dx * sa + dy * ca,
              d = math.sqrt(dx * dx + dy * dy);
          if (d > (material == 'spray' ? 1.6 : 1)) continue;
          if (tool == 'Eraser') {
            final remain = 1 - opacity;
            f.mass[i] *= remain;
            f.depth[i] *= remain;
            f.relief[i] *= remain;
            f.oilMass[i] *= remain;
            continue;
          }
          final tooth =
              paper?[((yy * 2) & 127) * 128 + ((xx * 2) & 127)] ?? 0.5;
          var shape = mask == null ? math.max(0, 1 - d) : coverage(mask, u, v);
          if (material == 'pencil') {
            shape = math.max(shape, math.max(0.0, 1 - d) * .75);
          }
          if (material == 'spray') {
            shape =
                math.exp(-d * d * 2) *
                (f.noise(xx * 1.7 + time, yy * 1.3) > .7 ? 1 : .18);
          }
          final flow =
              material == 'pencil'
                  ? 0.22
                  : material == 'crayon'
                  ? 0.48
                  : material == 'pastel'
                  ? 0.68
                  : material == 'spray'
                  ? 0.09
                  : .36;
          final deposit = (shape *
                  opacity *
                  flow *
                  ((1 - strength * .6) + strength * tooth * .6))
              .clamp(0, 1);
          if (deposit <= 0) continue;
          final old = f.mass[i],
              next = old + deposit,
              ratio = deposit / math.max(.00001, next);
          f.red[i] =
              old > 0 ? f.red[i] * (1 - ratio) + absorb[0] * ratio : absorb[0];
          f.green[i] =
              old > 0
                  ? f.green[i] * (1 - ratio) + absorb[1] * ratio
                  : absorb[1];
          f.blue[i] =
              old > 0 ? f.blue[i] * (1 - ratio) + absorb[2] * ratio : absorb[2];
          f.mass[i] = next;
          f.depth[i] += deposit * 2;
        }
      }
    }

    final p0 = points[from] as List;
    if (!resume) {
      dab(
        px.toDouble(),
        py.toDouble(),
        0,
        (p0.length > 2 ? p0[2] as num : .65).toDouble(),
      );
    }
    for (var j = from + 1; j < points.length; j++) {
      final p = points[j] as List,
          x = (p[0] as num) * width,
          y = (p[1] as num) * height,
          dx = x - px,
          dy = y - py,
          d = math.sqrt(dx * dx + dy * dy),
          step =
              material == 'pencil'
                  ? math.max(.25, nib * .12)
                  : math.max(.75, nib * .18),
          n = math.max(1, (d / step).ceil()),
          angle = math.atan2(dy, dx),
          sx = px,
          sy = py;
      for (var i = 1; i <= n; i++) {
        final xx = (sx + dx * i / n).toDouble(),
            yy = (sy + dy * i / n).toDouble();
        dab(xx, yy, angle, (p.length > 2 ? p[2] as num : .65).toDouble());
        px = xx;
        py = yy;
        time += .015 / n;
      }
    }
  }

  receive.listen((dynamic input) {
    final command = input as Map;
    final reply = command['reply'] as SendPort;
    try {
      if (command['type'] == 'init') {
        width = command['width'] as int;
        height = command['height'] as int;
        paper = command['paper'] as Float64List?;
        strength = (command['strength'] as num? ?? .5).toDouble();
        labels = command['labels'] as Int32List?;
        masks.addAll((command['masks'] as Map).cast<String, Float64List>());
        if (command['reset'] != false) {
          fields.clear();
          previous = [];
          previousStrokes = [];
          checkpoint = {};
        }
        reply.send({'ready': true});
        return;
      }
      if (command['type'] == 'replay') {
        final strokes = (command['strokes'] as List).cast<Map>();
        final signatures = strokes.map(jsonEncode).toList();
        var common = 0;
        while (common < signatures.length &&
            common < previous.length &&
            signatures[common] == previous[common]) {
          common++;
        }
        var start = common;
        if (common == previous.length) {
          // All committed strokes are already present; only render appended work.
        } else if (common == previous.length - 1 &&
            signatures.length >= previous.length) {
          final before = previousStrokes[common];
          final after = strokes[common];
          final oldPoints = before['points'] as List;
          final newPoints = after['points'] as List;
          final oldStyle = Map.of(before)..remove('points');
          final newStyle = Map.of(after)..remove('points');
          final appendOnly =
              oldPoints.isNotEmpty &&
              newPoints.length > oldPoints.length &&
              jsonEncode(oldStyle) == jsonEncode(newStyle) &&
              jsonEncode(oldPoints) ==
                  jsonEncode(newPoints.take(oldPoints.length).toList());
          if (appendOnly) {
            paintStroke(
              Map<String, dynamic>.from(after),
              from: oldPoints.length - 1,
              resume: true,
            );
            start = common + 1;
          } else {
            fields
              ..clear()
              ..addAll(checkpoint);
            start = common;
          }
        } else {
          fields.clear();
          start = 0;
        }
        for (var i = start; i < strokes.length; i++) {
          final stroke = Map<String, dynamic>.from(strokes[i]);
          if (i == strokes.length - 1) {
            checkpoint = Map.of(fields);
            final id = stroke['layerId'] as String? ?? 'base';
            if (fields[id] != null) checkpoint[id] = fields[id]!.copy();
          }
          paintStroke(stroke);
        }
        previous = signatures;
        previousStrokes = strokes;
        reply.send({
          'layers': {
            for (final entry in fields.entries)
              entry.key: TransferableTypedData.fromList([entry.value.rgba()]),
          },
          'width': width,
          'height': height,
        });
        return;
      }
      reply.send({'error': 'Unknown paint command'});
    } catch (e) {
      reply.send({'error': 'Paint rendering failed: ${e.runtimeType}'});
    }
  });
}
