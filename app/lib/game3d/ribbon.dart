import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ruach/core/logic/track_geometry.dart';
import 'package:ruach/core/models/track.dart';
import 'package:ruach/core/models/vec2.dart';

/// Raw mesh arrays: no engine types, so the builders below are tested
/// without a GPU. World mapping: the simulation's (x, y) becomes the scene's
/// (x, z); scene y is up.
final class MeshArrays {
  MeshArrays(this.positions, this.normals, this.indices);

  /// Three floats per vertex.
  final Float32List positions;

  /// Three floats per vertex, all pointing up.
  final Float32List normals;

  /// Triangles, both windings, so the strip shows from either side.
  final List<int> indices;

  int get vertexCount => positions.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;
}

/// Accumulates quads between two edge polylines.
final class _StripBuilder {
  final List<double> _p = <double>[];
  final List<int> _i = <int>[];

  void quad(Vec2 a0, Vec2 b0, Vec2 a1, Vec2 b1, double y) {
    final int base = _p.length ~/ 3;
    for (final Vec2 v in <Vec2>[a0, b0, a1, b1]) {
      _p
        ..add(v.x)
        ..add(y)
        ..add(v.y);
    }
    // 0 and 1 are the near edge pair, 2 and 3 the far pair.
    _i.addAll(<int>[base, base + 1, base + 2, base + 1, base + 3, base + 2]);
    _i.addAll(<int>[base, base + 2, base + 1, base + 1, base + 2, base + 3]);
  }

  /// A vertical quad standing on the ground between [a] and [b].
  void wallQuad(Vec2 a, Vec2 b, double y0, double y1) {
    final int base = _p.length ~/ 3;
    for (final (Vec2 v, double y) in <(Vec2, double)>[(a, y0), (a, y1), (b, y0), (b, y1)]) {
      _p
        ..add(v.x)
        ..add(y)
        ..add(v.y);
    }
    _i.addAll(<int>[base, base + 1, base + 2, base + 1, base + 3, base + 2]);
    _i.addAll(<int>[base, base + 2, base + 1, base + 1, base + 2, base + 3]);
  }

  MeshArrays build() {
    final int n = _p.length ~/ 3;
    final Float32List normals = Float32List(n * 3);
    for (int v = 0; v < n; v++) {
      normals[v * 3 + 1] = 1;
    }
    return MeshArrays(Float32List.fromList(_p), normals, List<int>.of(_i));
  }
}

/// Builds the road and kerb meshes from a track's real centreline.
abstract final class TrackMeshes {
  /// Metres between cross-sections.
  static const double step = 3;

  /// Width of each kerb in metres.
  static const double kerbWidth = 0.9;

  static int _sections(TrackGeometry g) => math.max(8, (g.length / step).ceil());

  /// One road mesh per surface that appears on the lap.
  static Map<SurfaceType, MeshArrays> road(TrackGeometry g) {
    final int n = _sections(g);
    final Map<SurfaceType, _StripBuilder> by = <SurfaceType, _StripBuilder>{};
    for (int i = 0; i < n; i++) {
      final double d0 = g.length * i / n;
      final double d1 = g.length * (i + 1) / n;
      final SurfaceType surface = g.surfaceAt((d0 + d1) / 2 / g.length);
      final (Vec2 l0, Vec2 r0) = _edges(g, d0);
      final (Vec2 l1, Vec2 r1) = _edges(g, d1);
      by.putIfAbsent(surface, _StripBuilder.new).quad(l0, r0, l1, r1, 0.08);
    }
    return <SurfaceType, MeshArrays>{
      for (final MapEntry<SurfaceType, _StripBuilder> e in by.entries) e.key: e.value.build(),
    };
  }

  /// The two kerb meshes: alternate sections go to the first and the second,
  /// so each can take its own colour.
  static (MeshArrays, MeshArrays) kerbs(TrackGeometry g) {
    final int n = _sections(g);
    final _StripBuilder a = _StripBuilder();
    final _StripBuilder b = _StripBuilder();
    for (int i = 0; i < n; i++) {
      final _StripBuilder target = i.isEven ? a : b;
      final double d0 = g.length * i / n;
      final double d1 = g.length * (i + 1) / n;
      for (final double sign in <double>[-1, 1]) {
        final (Vec2 in0, Vec2 out0) = _kerbEdges(g, d0, sign);
        final (Vec2 in1, Vec2 out1) = _kerbEdges(g, d1, sign);
        target.quad(in0, out0, in1, out1, 0.14);
      }
    }
    return (a.build(), b.build());
  }

  /// A low wall along both road edges, set back past the kerbs.
  static MeshArrays barrier(TrackGeometry g, {double height = 0.8, double gap = 0.8}) {
    final int n = _sections(g);
    final _StripBuilder b = _StripBuilder();
    for (int i = 0; i < n; i++) {
      final double d0 = g.length * i / n;
      final double d1 = g.length * (i + 1) / n;
      for (final double sign in <double>[-1, 1]) {
        b.wallQuad(_barrierPoint(g, d0, sign, gap), _barrierPoint(g, d1, sign, gap), 0, height);
      }
    }
    return b.build();
  }

  static Vec2 _barrierPoint(TrackGeometry g, double d, double sign, double gap) {
    final Vec2 side = g.tangentAt(d).perpendicular * sign;
    return g.positionAt(d) + side * (g.widthAt(d) / 2 + kerbWidth + gap);
  }

  /// Left and right road edges at [distance].
  static (Vec2, Vec2) _edges(TrackGeometry g, double distance) {
    final Vec2 c = g.positionAt(distance);
    final Vec2 side = g.tangentAt(distance).perpendicular;
    final double half = g.widthAt(distance) / 2;
    return (c - side * half, c + side * half);
  }

  static (Vec2, Vec2) _kerbEdges(TrackGeometry g, double distance, double sign) {
    final Vec2 c = g.positionAt(distance);
    final Vec2 side = g.tangentAt(distance).perpendicular * sign;
    final double half = g.widthAt(distance) / 2;
    return (c + side * half, c + side * (half + kerbWidth));
  }

  /// Positions for scenery: deterministic spots beside the road, clear of it.
  /// Each entry is (x, z, size from 0 to 1).
  static List<(double, double, double)> scenery(TrackGeometry g, int seed, {double spacing = 40}) {
    final math.Random rng = math.Random(seed);
    final List<(double, double, double)> out = <(double, double, double)>[];
    final int count = math.max(4, (g.length / spacing).round());
    for (int i = 0; i < count; i++) {
      final double d = g.length * (i + rng.nextDouble() * 0.8) / count;
      final Vec2 c = g.positionAt(d);
      final Vec2 side = g.tangentAt(d).perpendicular * (rng.nextBool() ? 1.0 : -1.0);
      final double off = g.widthAt(d) / 2 + kerbWidth + 5 + rng.nextDouble() * 22;
      final Vec2 p = c + side * off;
      out.add((p.x, p.y, rng.nextDouble()));
    }
    return out;
  }
}
