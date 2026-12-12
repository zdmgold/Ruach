import 'dart:math' as math;

import 'package:ruach/core/models/vec2.dart';

/// Turns a handful of anchor points into a smooth closed lap outline.
///
/// Two ways of rounding: [chaikin] cuts the corners repeatedly for flowing
/// roads; [fillet] puts a true circular arc of a chosen radius on every corner
/// for tracks made of straights and hairpins. [resample] then spaces the points
/// evenly along the road. The shapes are designed and checked in
/// `tools/tracks/shapes.py`, which mirrors this file.
abstract final class TrackOutline {
  static List<Vec2> chaikin(List<Vec2> points, int iterations) {
    List<Vec2> p = points;
    for (int it = 0; it < iterations; it++) {
      final List<Vec2> out = <Vec2>[];
      for (int i = 0; i < p.length; i++) {
        final Vec2 a = p[i];
        final Vec2 b = p[(i + 1) % p.length];
        out
          ..add(Vec2(.75 * a.x + .25 * b.x, .75 * a.y + .25 * b.y))
          ..add(Vec2(.25 * a.x + .75 * b.x, .25 * a.y + .75 * b.y));
      }
      p = out;
    }
    return p;
  }

  static List<Vec2> fillet(List<Vec2> poly, double radius) {
    final int n = poly.length;
    final List<Vec2> out = <Vec2>[];
    for (int i = 0; i < n; i++) {
      final Vec2 a = poly[(i - 1 + n) % n];
      final Vec2 b = poly[i];
      final Vec2 c = poly[(i + 1) % n];
      final double v1x = a.x - b.x, v1y = a.y - b.y, v2x = c.x - b.x, v2y = c.y - b.y;
      final double l1 = math.sqrt(v1x * v1x + v1y * v1y);
      final double l2 = math.sqrt(v2x * v2x + v2y * v2y);
      final double u1x = v1x / l1, u1y = v1y / l1, u2x = v2x / l2, u2y = v2y / l2;
      final double ang = math.acos((u1x * u2x + u1y * u2y).clamp(-1.0, 1.0));
      if (ang > math.pi - 1e-3) {
        out.add(b);
        continue;
      }
      final double d = math.min(radius / math.tan(ang / 2), math.min(l1, l2) * .48);
      final double rr = d * math.tan(ang / 2);
      final double p1x = b.x + u1x * d, p1y = b.y + u1y * d;
      final double p2x = b.x + u2x * d, p2y = b.y + u2y * d;
      final double bx = u1x + u2x, by = u1y + u2y;
      final double bl = math.sqrt(bx * bx + by * by);
      final double cx = b.x + bx / bl * rr / math.sin(ang / 2);
      final double cy = b.y + by / bl * rr / math.sin(ang / 2);
      final double a1 = math.atan2(p1y - cy, p1x - cx);
      final double a2 = math.atan2(p2y - cy, p2x - cx);
      final double da = ((a2 - a1 + math.pi) % (2 * math.pi)) - math.pi;
      final int steps = math.max(3, (da.abs() / .08).floor());
      for (int k = 0; k <= steps; k++) {
        final double t = a1 + da * k / steps;
        out.add(Vec2(cx + rr * math.cos(t), cy + rr * math.sin(t)));
      }
    }
    return out;
  }

  static List<Vec2> resample(List<Vec2> pts, int count) {
    final int m = pts.length;
    final List<double> seg = <double>[
      for (int i = 0; i < m; i++) _dist(pts[i], pts[(i + 1) % m]),
    ];
    final double total = seg.fold(0, (double a, double b) => a + b);
    final List<Vec2> out = <Vec2>[];
    double acc = 0;
    int j = 0;
    for (int k = 0; k < count; k++) {
      final double target = total * k / count;
      while (acc + seg[j] < target) {
        acc += seg[j];
        j = (j + 1) % m;
      }
      final double t = (target - acc) / seg[j];
      final Vec2 a = pts[j];
      final Vec2 b = pts[(j + 1) % m];
      out.add(Vec2(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t));
    }
    return out;
  }

  static double _dist(Vec2 a, Vec2 b) {
    final double dx = a.x - b.x, dy = a.y - b.y;
    return math.sqrt(dx * dx + dy * dy);
  }
}
