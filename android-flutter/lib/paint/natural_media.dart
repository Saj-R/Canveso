import 'dart:math' as math;
import 'dart:typed_data';

/// Numerical port of iOS NaturalMediaSurface (NaturalMedia.swift).
/// Coefficients, optical-density model and conservative transport are shared
/// by both Flutter targets. Coordinates below are simulation cells.
class NaturalMedia {
  final int width, height;
  late final Float64List red,
      green,
      blue,
      mass,
      depth,
      oilMass,
      relief,
      wet,
      absorbency,
      clock;
  Int32List? labels;
  int? region;
  List<double>? carried;
  double? previousX, previousY;
  double strokeLength = 0, strokeSeed = 0;
  NaturalMedia(this.width, this.height) {
    final n = width * height;
    red = Float64List(n);
    green = Float64List(n);
    blue = Float64List(n);
    mass = Float64List(n);
    depth = Float64List(n);
    oilMass = Float64List(n);
    relief = Float64List(n);
    wet = Float64List(n);
    absorbency = Float64List(n)..fillRange(0, n, .5);
    clock = Float64List(n);
  }
  NaturalMedia copy() {
    final result = NaturalMedia(width, height);
    final source = [
      red,
      green,
      blue,
      mass,
      depth,
      oilMass,
      relief,
      wet,
      absorbency,
      clock,
    ];
    final target = [
      result.red,
      result.green,
      result.blue,
      result.mass,
      result.depth,
      result.oilMass,
      result.relief,
      result.wet,
      result.absorbency,
      result.clock,
    ];
    for (var i = 0; i < source.length; i++) {
      target[i].setAll(0, source[i]);
    }
    result.labels = labels;
    result.region = region;
    result.strokeSeed = strokeSeed;
    result.strokeLength = strokeLength;
    result.carried = carried == null ? null : List.of(carried!);
    result.previousX = previousX;
    result.previousY = previousY;
    return result;
  }

  bool allowed(int i) =>
      labels == null || region == null || labels![i] == region;
  double absorption(double v) => -math.log(v.clamp(.003, 1));
  void begin() {
    carried = null;
    previousX = previousY = null;
    strokeLength = 0;
    strokeSeed += 17.31;
  }

  double noise(double x, double y) {
    double hash(int x, int y) {
      var h =
          ((x & 0xffffffff) * 374761393 + (y & 0xffffffff) * 668265263) &
          0xffffffff;
      h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff;
      return (h ^ (h >> 16)) / 0xffffffff;
    }

    final ix = x.floor(),
        iy = y.floor(),
        fx = x - x.floor(),
        fy = y - y.floor();
    final a = fx * fx * (3 - 2 * fx), b = fy * fy * (3 - 2 * fy);
    return (hash(ix, iy) * (1 - a) + hash(ix + 1, iy) * a) * (1 - b) +
        (hash(ix, iy + 1) * (1 - a) + hash(ix + 1, iy + 1) * a) * b;
  }

  (int, int, int, int) bounds(double x, double y, double radius) => (
    math.max(0, (x - radius).floor()),
    math.min(width - 1, (x + radius).ceil()),
    math.max(0, (y - radius).floor()),
    math.min(height - 1, (y + radius).ceil()),
  );
  void dab({
    required double x,
    required double y,
    required double radius,
    required double angle,
    required int color,
    required double load,
    required double water,
    required double pressure,
    required bool oil,
    required bool knife,
    required double time,
    required double Function(double, double) grain,
    double Function(double, double)? shape,
  }) {
    if (load <= 0) return;
    final r = absorption(((color >> 16) & 255) / 255),
        g = absorption(((color >> 8) & 255) / 255),
        b = absorption((color & 255) / 255);
    final (x0, x1, y0, y1) = bounds(x, y, math.max(radius * 1.65, radius + 4));
    if (x1 <= x0 || y1 <= y0) return;
    final ca = math.cos(angle), sa = math.sin(angle);
    var pr = 0.0, pg = 0.0, pb = 0.0, pw = 0.0;
    final sr = math.max(1, (radius / 2.5).floor());
    for (
      var yy = math.max(0, y.floor() - sr);
      yy <= math.min(height - 1, y.floor() + sr);
      yy += 2
    ) {
      for (
        var xx = math.max(0, x.floor() - sr);
        xx <= math.min(width - 1, x.floor() + sr);
        xx += 2
      ) {
        final i = yy * width + xx;
        if (!allowed(i)) continue;
        final moisture = math.max(
              0,
              wet[i] - math.max(0, time - clock[i]) / (oil ? 180 : 35),
            ),
            weight = mass[i] * moisture;
        pr += red[i] * weight;
        pg += green[i] * weight;
        pb += blue[i] * weight;
        pw += weight;
      }
    }
    if (pw > .001) {
      final picked = [pr / pw, pg / pw, pb / pw];
      carried =
          carried == null
              ? picked
              : List.generate(3, (i) => carried![i] * .55 + picked[i] * .45);
    }
    final travel =
        previousX == null
            ? 0.0
            : math.sqrt(
              math.pow(x - previousX!, 2) + math.pow(y - previousY!, 2),
            );
    previousX = x;
    previousY = y;
    strokeLength += travel * 2;
    final carry = oil ? 0.28 : .32 * water;
    var rr = r, gg = g, bb = b;
    if (carried != null) {
      rr = r * (1 - carry) + carried![0] * carry;
      gg = g * (1 - carry) + carried![1] * carry;
      bb = b * (1 - carry) + carried![2] * carry;
      final reload = 1 - math.exp(-travel / math.max(1, radius * 3));
      carried = [
        carried![0] * (1 - reload) + r * reload,
        carried![1] * (1 - reload) + g * reload,
        carried![2] * (1 - reload) + b * reload,
      ];
    }
    if (travel > .005) {
      transport(
        x,
        y,
        radius,
        ca * math.min(travel, radius * .3),
        sa * math.min(travel, radius * .3),
        oil ? 0.32 * pressure : .52 * water,
        oil ? 0 : water * .25,
        time,
      );
      if (!oil && water > .25) stir(x, y, radius, water * .07, true);
    }
    for (var yy = y0; yy <= y1; yy++) {
      for (var xx = x0; xx <= x1; xx++) {
        final dx = xx - x,
            dy = yy - y,
            u = (dx * ca + dy * sa) / math.max(.5, radius),
            v = (-dx * sa + dy * ca) / math.max(.5, radius);
        final distance =
            oil
                ? (knife
                    ? math.max(u.abs() / .65, v.abs())
                    : math.sqrt(u * u / .65 + v * v))
                : math.sqrt(u * u + v * v);
        if (distance >= (oil ? 1 : 1.6)) continue;
        final i = yy * width + xx;
        if (!allowed(i)) continue;
        final tooth = grain(xx * 2.0, yy * 2.0);
        absorbency[i] = tooth;
        final remaining = math.max(
          0,
          wet[i] - math.max(0, time - clock[i]) / (oil ? 180 : 35),
        );
        final irregular = (noise(xx * .11, yy * .11) - .5) * .14 * water;
        final edge = ((1 - distance + irregular) * (oil ? 5 : 11 - water * 4))
                .clamp(0, 1),
            fringe = oil ? 0 : math.max(0, 1 - distance / 1.5) * water * .09;
        final lateral = v * radius * 2,
            wander = (noise(strokeLength * .035, strokeSeed) - .5) * 4,
            bundles = noise(
              (lateral + wander) * .19,
              strokeLength * .027 + strokeSeed,
            ),
            fine = noise(lateral * .63, strokeLength * .09 + strokeSeed);
        final strands =
                oil
                    ? (knife
                        ? 0.85 + bundles * .15
                        : .25 + bundles * .60 + fine * .15)
                    : 1.0,
            raw = math.max(0, shape?.call(u, v) ?? 1),
            coverage =
                oil
                    ? 0.05 + math.pow(raw, .6).toDouble() * .95
                    : math.pow(raw, .42).toDouble();
        final deposit = math.max(
          0.0,
          (edge + fringe) *
              coverage *
              load *
              (oil ? 0.26 : .14 * (1 - water * .48)) *
              strands *
              (oil ? 0.8 + tooth * .2 : .28 + (1 - tooth) * .72),
        );
        var inputR = rr, inputG = gg, inputB = bb;
        if (remaining > .05) {
          var total = 0.0, ar = 0.0, ag = 0.0, ab = 0.0;
          for (final neighbor in [
            i,
            yy * width + math.max(0, xx - 1),
            yy * width + math.min(width - 1, xx + 1),
            math.max(0, yy - 1) * width + xx,
            math.min(height - 1, yy + 1) * width + xx,
          ]) {
            final j = neighbor.toInt();
            if (!allowed(j) || wet[j] <= .05 || mass[j] <= 0) continue;
            final weight = mass[j] * wet[j];
            total += weight;
            ar += red[j] * weight;
            ag += green[j] * weight;
            ab += blue[j] * weight;
          }
          if (total > 0) {
            final pickup = math.min(.75, remaining * (oil ? 0.6 : water * .35));
            inputR = rr * (1 - pickup) + ar / total * pickup;
            inputG = gg * (1 - pickup) + ag / total * pickup;
            inputB = bb * (1 - pickup) + ab / total * pickup;
          }
        }
        final old = mass[i], ratio = deposit / math.max(.0001, old + deposit);
        red[i] = old > 0 ? red[i] * (1 - ratio) + inputR * ratio : inputR;
        green[i] = old > 0 ? green[i] * (1 - ratio) + inputG * ratio : inputG;
        blue[i] = old > 0 ? blue[i] * (1 - ratio) + inputB * ratio : inputB;
        mass[i] = old + deposit;
        depth[i] += deposit * (oil ? 3.2 : 1.4);
        if (oil) oilMass[i] += deposit;
        wet[i] = math.max(remaining, water).toDouble();
        clock[i] = time;
        if (oil) {
          final crest = .65 + bundles * .55 + fine * .12,
              target =
                  relief[i] +
                  deposit *
                      (.25 + pressure) *
                      load *
                      crest /
                      (1 + relief[i] * .22);
          relief[i] = math.min(
            4,
            knife
                ? relief[i] * .88 +
                    target * .12 +
                    deposit * math.pow(v.abs(), 4) * 1.2
                : target,
          );
        }
      }
    }
    if (!oil && water > .1) diffuse(x0, x1, y0, y1, time, 2);
  }

  void transport(
    double x,
    double y,
    double radius,
    double dx,
    double dy,
    double strength,
    double rewet,
    double time,
  ) {
    final reach = math.max(1.5, radius),
        padding = math.max(dx.abs(), dy.abs()) + 2;
    final (x0, x1, y0, y1) = bounds(x, y, reach + padding);
    if (x1 <= x0 || y1 <= y0 || strength <= 0) return;
    final tw = x1 - x0 + 1, n = tw * (y1 - y0 + 1);
    final dm = Float64List(n),
        dr = Float64List(n),
        dg = Float64List(n),
        db = Float64List(n),
        dd = Float64List(n),
        dh = Float64List(n),
        dw = Float64List(n),
        doo = Float64List(n);
    for (var yy = y0; yy <= y1; yy++) {
      for (var xx = x0; xx <= x1; xx++) {
        final i = yy * width + xx;
        if (!allowed(i) || mass[i] <= .000001) continue;
        final ux = (xx - x) / reach,
            uy = (yy - y) / reach,
            d2 = ux * ux + uy * uy;
        if (d2 >= 1) continue;
        final falloff = (1 - d2) * (1 - d2),
            fraction = math.min(.7, strength * falloff),
            shear = (noise(xx * .08, yy * .08) - .5) * .22;
        final tx = xx + dx - dy * shear,
            ty = yy + dy + dx * shear,
            ix = tx.floor(),
            iy = ty.floor(),
            fx = tx - ix,
            fy = ty - iy,
            a = (yy - y0) * tw + xx - x0;
        for (var oy = 0; oy < 2; oy++) {
          for (var ox = 0; ox < 2; ox++) {
            final nx = ix + ox, ny = iy + oy;
            if (nx < x0 || nx > x1 || ny < y0 || ny > y1) continue;
            final j = ny * width + nx;
            if (j == i || !allowed(j)) continue;
            final f =
                    fraction *
                    (ox == 0 ? 1 - fx : fx) *
                    (oy == 0 ? 1 - fy : fy),
                b = (ny - y0) * tw + nx - x0,
                m = mass[i] * f,
                r = red[i] * m,
                g = green[i] * m,
                bl = blue[i] * m;
            dm[a] -= m;
            dm[b] += m;
            dr[a] -= r;
            dr[b] += r;
            dg[a] -= g;
            dg[b] += g;
            db[a] -= bl;
            db[b] += bl;
            final d = depth[i] * f,
                h = relief[i] * f,
                o = oilMass[i] * f,
                w = wet[i] * f;
            dd[a] -= d;
            dd[b] += d;
            dh[a] -= h;
            dh[b] += h;
            doo[a] -= o;
            doo[b] += o;
            dw[a] -= w;
            dw[b] += w;
          }
        }
        if (rewet > 0) {
          wet[i] = math.max(wet[i], rewet * falloff);
          clock[i] = time;
        }
      }
    }
    for (var yy = y0; yy <= y1; yy++) {
      for (var xx = x0; xx <= x1; xx++) {
        final i = yy * width + xx,
            k = (yy - y0) * tw + xx - x0,
            old = mass[i],
            next = math.max(0.0, old + dm[k]);
        if (next > .000001) {
          red[i] = math.max(0, (red[i] * old + dr[k]) / next);
          green[i] = math.max(0, (green[i] * old + dg[k]) / next);
          blue[i] = math.max(0, (blue[i] * old + db[k]) / next);
        }
        mass[i] = next;
        depth[i] = math.max(0, depth[i] + dd[k]);
        relief[i] = math.max(0, relief[i] + dh[k]);
        oilMass[i] = (oilMass[i] + doo[k]).clamp(0, next);
        wet[i] = (wet[i] + dw[k]).clamp(0, 1);
      }
    }
  }

  void blend(
    double x,
    double y,
    double fromX,
    double fromY,
    double radius,
    double strength,
    double water,
    double time,
  ) {
    final dx = x - fromX, dy = y - fromY, length = math.sqrt(dx * dx + dy * dy);
    if (length < .005) return;
    final scale = math.min(1, radius * .35 / length);
    transport(
      x,
      y,
      radius * 1.35,
      dx * scale,
      dy * scale,
      strength * .85,
      water * .5,
      time,
    );
    stir(x, y, radius * 1.2, strength * .10, false);
    if (water > .1) {
      final (x0, x1, y0, y1) = bounds(x, y, radius * 1.6);
      diffuse(x0, x1, y0, y1, time, 1);
    }
  }

  void stir(double x, double y, double radius, double strength, bool wetOnly) {
    final (x0, x1, y0, y1) = bounds(x, y, radius);
    if (x1 <= x0 || y1 <= y0) return;
    final tw = x1 - x0 + 1,
        n = tw * (y1 - y0 + 1),
        offset = (radius * .18).floor().clamp(1, 8);
    final dr = Float64List(n), dg = Float64List(n), db = Float64List(n);
    for (var yy = y0; yy <= y1; yy++) {
      for (var xx = x0; xx <= x1; xx++) {
        final i = yy * width + xx, a = (yy - y0) * tw + xx - x0;
        if (!allowed(i) ||
            mass[i] <= .00001 ||
            (wetOnly && (wet[i] <= .1 || oilMass[i] >= .001))) {
          continue;
        }
        final distance =
            math.sqrt(math.pow(xx - x, 2) + math.pow(yy - y, 2)) / radius;
        if (distance >= 1) continue;
        for (final (dx, dy) in [
          (offset, 0),
          (0, offset),
          (offset, offset),
          (offset, -offset),
        ]) {
          final nx = xx + dx, ny = yy + dy;
          if (nx < x0 || nx > x1 || ny < y0 || ny > y1) continue;
          final j = ny * width + nx, b = (ny - y0) * tw + nx - x0;
          if (!allowed(j) ||
              mass[j] <= .00001 ||
              (wetOnly && (wet[j] <= .1 || oilMass[j] >= .001))) {
            continue;
          }
          var inside = true;
          if (labels != null) {
            for (var step = 1; step < offset; step++) {
              if (!allowed(
                (yy + dy * step ~/ offset) * width + xx + dx * step ~/ offset,
              )) {
                inside = false;
                break;
              }
            }
          }
          if (!inside) continue;
          final parcel =
                  math.min(mass[i], mass[j]) *
                  math.min(.10, strength) *
                  (1 - distance * distance),
              r = (red[j] - red[i]) * parcel,
              g = (green[j] - green[i]) * parcel,
              bf = (blue[j] - blue[i]) * parcel;
          dr[a] += r;
          dr[b] -= r;
          dg[a] += g;
          dg[b] -= g;
          db[a] += bf;
          db[b] -= bf;
        }
      }
    }
    for (var yy = y0; yy <= y1; yy++) {
      for (var xx = x0; xx <= x1; xx++) {
        final i = yy * width + xx, k = (yy - y0) * tw + xx - x0;
        if (mass[i] <= .00001) continue;
        red[i] = math.max(0, red[i] + dr[k] / mass[i]);
        green[i] = math.max(0, green[i] + dg[k] / mass[i]);
        blue[i] = math.max(0, blue[i] + db[k] / mass[i]);
      }
    }
  }

  void diffuse(int x0, int x1, int y0, int y1, double time, int steps) {
    final tw = x1 - x0 + 1, th = y1 - y0 + 1;
    if (tw <= 0 || th <= 0) return;
    for (var step = 0; step < steps; step++) {
      final dm = Float64List(tw * th),
          dr = Float64List(tw * th),
          dg = Float64List(tw * th),
          db = Float64List(tw * th),
          dw = Float64List(tw * th),
          dd = Float64List(tw * th);
      for (var yy = y0; yy <= y1; yy++) {
        for (var xx = x0; xx <= x1; xx++) {
          final i = yy * width + xx, a = (yy - y0) * tw + xx - x0;
          if (!allowed(i)) continue;
          final wi = math.max(0, wet[i] - math.max(0, time - clock[i]) / 35);
          for (final (nx, ny) in [(xx + 1, yy), (xx, yy + 1)]) {
            if (nx > x1 || ny > y1) continue;
            final j = ny * width + nx, b = (ny - y0) * tw + nx - x0;
            if (!allowed(j)) continue;
            final wj = math.max(0, wet[j] - math.max(0, time - clock[j]) / 35),
                wick = (wj - wi) * .16;
            dw[a] += wick;
            dw[b] -= wick;
            final permeability = .65 + noise(xx * .15, yy * .15) * .35,
                rate =
                    (math.min(wi, wj) * .17 + math.max(wi, wj) * .025) *
                    permeability;
            if (rate <= .0001) continue;
            final mi =
                    math.max(0, mass[i] - oilMass[i]) *
                    (.25 + absorbency[i] * .75) *
                    wi,
                mj =
                    math.max(0, mass[j] - oilMass[j]) *
                    (.25 + absorbency[j] * .75) *
                    wj,
                m = (mj - mi) * rate,
                r = (red[j] * mj - red[i] * mi) * rate,
                g = (green[j] * mj - green[i] * mi) * rate,
                bf = (blue[j] * mj - blue[i] * mi) * rate,
                d =
                    (depth[j] * mj / math.max(.00001, mass[j]) -
                        depth[i] * mi / math.max(.00001, mass[i])) *
                    rate;
            dm[a] += m;
            dm[b] -= m;
            dr[a] += r;
            dr[b] -= r;
            dg[a] += g;
            dg[b] -= g;
            db[a] += bf;
            db[b] -= bf;
            dd[a] += d;
            dd[b] -= d;
          }
        }
      }
      for (var yy = y0; yy <= y1; yy++) {
        for (var xx = x0; xx <= x1; xx++) {
          final i = yy * width + xx,
              k = (yy - y0) * tw + xx - x0,
              old = mass[i],
              next = math.max(0.0, old + dm[k]);
          if (next > .000001) {
            red[i] = math.max(0, (red[i] * old + dr[k]) / next);
            green[i] = math.max(0, (green[i] * old + dg[k]) / next);
            blue[i] = math.max(0, (blue[i] * old + db[k]) / next);
          }
          mass[i] = next;
          depth[i] = math.max(0, depth[i] + dd[k]);
          wet[i] = math.max(
            0,
            wet[i] - math.max(0, time - clock[i]) / 35 + dw[k],
          );
          clock[i] = time;
        }
      }
    }
  }

  Uint8List rgba() {
    final bytes = Uint8List(width * height * 4);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final i = y * width + x;
        if (depth[i] <= 0) continue;
        final a = 1 - math.exp(-depth[i]);
        var shade = 1.0, shine = 0.0;
        if (relief[i] > 0) {
          final nx =
                  relief[y * width + math.max(0, x - 1)] -
                  relief[y * width + math.min(width - 1, x + 1)],
              ny =
                  relief[math.max(0, y - 1) * width + x] -
                  relief[math.min(height - 1, y + 1) * width + x];
          shade = (1 + nx * .35 - ny * .5).clamp(.8, 1.1);
          shine = ((nx - ny) * .12).clamp(0, .06);
        }
        final alpha = a * 255;
        bytes[i * 4] =
            ((math.exp(-red[i]) * shade + shine).clamp(0, 1) * alpha).round();
        bytes[i * 4 + 1] =
            ((math.exp(-green[i]) * shade + shine).clamp(0, 1) * alpha).round();
        bytes[i * 4 + 2] =
            ((math.exp(-blue[i]) * shade + shine).clamp(0, 1) * alpha).round();
        bytes[i * 4 + 3] = (a * 255).round();
      }
    }
    return bytes;
  }
}
