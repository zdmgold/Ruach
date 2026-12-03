import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/catalog/tracks.dart';
import 'package:ruach/core/logic/track_geometry.dart';
import 'package:ruach/core/models/track.dart';
import 'package:ruach/game3d/ribbon.dart';
import 'package:ruach/game3d/track_look.dart';

void main() {
  final List<Track> tracks = TrackCatalog.all;

  test('every prop model file exists on disk', () {
    for (final String path in PropModels.all()) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  test('every track has a look with at least one prop and a sensible spacing', () {
    for (final Track t in tracks) {
      final TrackLook look = TrackLook.of(t);
      expect(look.props, isNotEmpty, reason: t.id);
      expect(look.props.values.every((int w) => w > 0), isTrue);
      expect(look.spacing, inInclusiveRange(20, 100));
    }
  });

  test('the tracks do not all look alike', () {
    final Set<String> signatures = <String>{
      for (final Track t in tracks)
        () {
          final TrackLook l = TrackLook.of(t);
          final List<String> kinds = l.props.keys.map((Prop p) => p.name).toList()..sort();
          return '${l.ground.toARGB32()}|${kinds.join(',')}|${l.barrier != null}|${l.horizon}';
        }(),
    };
    expect(signatures.length, greaterThanOrEqualTo(6));
  });

  test('a desert track gets sand, dead trees and rocks; a pine track gets pines', () {
    final Track desert = tracks.firstWhere((Track t) => t.sceneryTags.contains('dunes'));
    final TrackLook d = TrackLook.of(desert);
    expect(d.ground, const Color(0xFFFFB85C));
    expect(d.props.keys, containsAll(<Prop>[Prop.dead, Prop.rock]));
    final Track pines = tracks.firstWhere((Track t) => t.sceneryTags.contains('pines'));
    expect(TrackLook.of(pines).props.keys, contains(Prop.pine));
  });

  test('pick follows the weights and covers the whole range', () {
    const TrackLook look = TrackLook(
      ground: Color(0xFF000000),
      zenith: (0, 0, 0),
      horizon: (0, 0, 0),
      props: <Prop, int>{Prop.palm: 1, Prop.rock: 3},
      spacing: 40,
      barrier: null,
    );
    expect(look.pick(0), Prop.palm);
    expect(look.pick(0.24), Prop.palm);
    expect(look.pick(0.26), Prop.rock);
    expect(look.pick(0.999999), Prop.rock);
  });

  test('guardrail tracks get a silver barrier mesh with valid triangles', () {
    final Track t = tracks.firstWhere((Track t) => t.sceneryTags.contains('guardrails'));
    expect(TrackLook.of(t).barrier, isNotNull);
    final MeshArrays m = TrackMeshes.barrier(TrackGeometry.of(t));
    expect(m.triangleCount, greaterThan(0));
    expect(m.indices.every((int i) => i >= 0 && i < m.vertexCount), isTrue);
  });
}
