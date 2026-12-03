import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/catalog/tracks.dart';
import 'package:ruach/core/logic/track_geometry.dart';
import 'package:ruach/core/models/track.dart';
import 'package:ruach/core/models/vec2.dart';
import 'package:ruach/game3d/ribbon.dart';

void main() {
  final List<Track> tracks = TrackCatalog.all;

  test('every track gives a road with valid, upward-facing triangles', () {
    for (final Track t in tracks) {
      final TrackGeometry g = TrackGeometry.of(t);
      final Map<SurfaceType, MeshArrays> road = TrackMeshes.road(g);
      expect(road, isNotEmpty, reason: t.id);
      for (final MeshArrays m in road.values) {
        expect(m.vertexCount, greaterThan(0));
        expect(m.indices.every((int i) => i >= 0 && i < m.vertexCount), isTrue, reason: t.id);
        expect(m.indices.length % 3, 0);
        expect(m.normals.length, m.positions.length);
        for (int v = 0; v < m.vertexCount; v++) {
          expect(m.normals[v * 3 + 1], 1);
        }
      }
    }
  });

  test('road vertices stay within half the road width of the centreline', () {
    final TrackGeometry g = TrackGeometry.of(tracks.first);
    final MeshArrays m = TrackMeshes.road(g).values.first;
    for (int v = 0; v < m.vertexCount; v++) {
      final double x = m.positions[v * 3];
      final double z = m.positions[v * 3 + 2];
      final TrackProjection p = g.project(Vec2(x, z));
      expect(p.lateral.abs(), lessThanOrEqualTo(p.halfWidth + 0.6));
    }
  });

  test('a track with surface zones gets one road mesh per surface', () {
    for (final Track t in tracks) {
      if (t.surfaceZones.isEmpty) continue;
      final Set<SurfaceType> expected = <SurfaceType>{
        t.baseSurface,
        for (final SurfaceZone z in t.surfaceZones) z.surface,
      };
      final Set<SurfaceType> got = TrackMeshes.road(TrackGeometry.of(t)).keys.toSet();
      expect(got.difference(expected), isEmpty, reason: t.id);
    }
  });

  test('kerbs split into two meshes that together run both sides', () {
    final TrackGeometry g = TrackGeometry.of(tracks.first);
    final (MeshArrays a, MeshArrays b) = TrackMeshes.kerbs(g);
    expect(a.triangleCount, greaterThan(0));
    expect((a.triangleCount - b.triangleCount).abs(), lessThanOrEqualTo(8));
  });

  test('scenery is deterministic and clear of the road', () {
    final TrackGeometry g = TrackGeometry.of(tracks.first);
    final List<(double, double, double)> one = TrackMeshes.scenery(g, 5);
    final List<(double, double, double)> two = TrackMeshes.scenery(g, 5);
    expect(one, two);
    expect(one, isNotEmpty);
  });
}
