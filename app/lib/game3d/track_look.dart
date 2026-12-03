import 'dart:ui';

import 'package:ruach/core/models/track.dart';
import 'package:ruach/theme/tokens.dart';

/// The kinds of roadside prop the 3D view can place.
enum Prop { palm, pine, oak, dead, rock }

/// How one track looks around the road: ground, sky and what grows beside it.
/// Built from the track's own scenery tags so all 16 tracks differ without a
/// hand-made scene for each. Pure data, tested without a GPU.
final class TrackLook {
  const TrackLook({
    required this.ground,
    required this.zenith,
    required this.horizon,
    required this.props,
    required this.spacing,
    required this.barrier,
  });

  final Color ground;

  /// Sky colour straight up and at the horizon, as 0 to 1 red, green, blue.
  final (double, double, double) zenith;
  final (double, double, double) horizon;

  /// Prop kinds with whole-number weights; never empty.
  final Map<Prop, int> props;

  /// Metres of road per prop.
  final double spacing;

  /// A roadside barrier along both edges: silver for guardrails, stone for walls.
  final Color? barrier;

  static const Color _silver = Color(0xFFC9CED6);
  static const Color _stone = Color(0xFF9A8F80);

  static TrackLook of(Track t) {
    final Set<String> tags = t.sceneryTags.toSet();
    final Map<Prop, int> w = <Prop, int>{};
    void add(Prop p, int n) => w[p] = (w[p] ?? 0) + n;
    for (final String tag in tags) {
      switch (tag) {
        case 'palms' || 'reeds' || 'sea' || 'harbour' || 'sea_view':
          add(Prop.palm, 3);
        case 'pines' || 'ridge' || 'peaks' || 'mountain' || 'cypress':
          add(Prop.pine, 3);
          add(Prop.rock, 1);
        case 'oaks' || 'orchard' || 'olives' || 'valley' || 'hills' || 'stream' || 'lake' || 'boats' || 'canal':
          add(Prop.oak, 2);
        case 'dunes' || 'scrub' || 'mesas' || 'cacti' || 'dust_wall' || 'caravan_road':
          add(Prop.dead, 2);
          add(Prop.rock, 2);
        case 'walls' || 'stone_steps' || 'tombs' || 'gates' || 'market' || 'columns' || 'milestones':
          add(Prop.rock, 1);
      }
    }
    if (w.isEmpty) {
      add(Prop.oak, 2);
      add(Prop.pine, 1);
    }
    final int desert = (w[Prop.dead] ?? 0);
    final bool dry = desert >= 2 || t.baseSurface == SurfaceType.sand;
    final bool forest = (w[Prop.pine] ?? 0) + (w[Prop.oak] ?? 0) >= 3;
    final bool dusty = tags.contains('dust_wall');
    final bool sea = tags.contains('sea') || tags.contains('harbour') || tags.contains('sea_view');
    Color ground = dry ? WorldColors.groundSand : WorldColors.groundGrass;
    if (forest && !dry) ground = Color.lerp(ground, const Color(0xFF2F6B3A), 0.35)!;
    if (tags.contains('peaks') || tags.contains('mountain')) {
      ground = Color.lerp(ground, const Color(0xFF8A8F86), 0.35)!;
    }
    return TrackLook(
      ground: ground,
      zenith: sea ? (0.15, 0.42, 0.95) : (0.25, 0.5, 0.9),
      horizon: dusty ? (0.93, 0.8, 0.6) : (dry ? (0.95, 0.88, 0.75) : (0.8, 0.88, 0.95)),
      props: w,
      spacing: dry ? 70 : (forest ? 34 : 45),
      barrier: tags.contains('guardrails')
          ? _silver
          : (tags.contains('walls') || tags.contains('stone_steps') ? _stone : null),
    );
  }

  /// Picks a prop from [u] in 0 up to 1, by weight.
  Prop pick(double u) {
    final int total = props.values.fold(0, (int a, int b) => a + b);
    int target = (u * total).floor().clamp(0, total - 1);
    for (final MapEntry<Prop, int> e in props.entries) {
      if (target < e.value) return e.key;
      target -= e.value;
    }
    return props.keys.first;
  }
}

/// Model files for each prop, with the scale that turns the model (about 5 m
/// tall at 0.01) into world metres.
abstract final class PropModels {
  static const Map<Prop, List<String>> files = <Prop, List<String>>{
    Prop.palm: <String>['PalmTree_1', 'PalmTree_2'],
    Prop.pine: <String>['PineTree_1', 'PineTree_2'],
    Prop.oak: <String>['NormalTree_1'],
    Prop.dead: <String>['DeadTree_1'],
    Prop.rock: <String>['Rock_1', 'Rock_2', 'Rock_3'],
  };

  static const Map<Prop, double> scale = <Prop, double>{
    Prop.palm: 0.011,
    Prop.pine: 0.012,
    Prop.oak: 0.011,
    Prop.dead: 0.010,
    Prop.rock: 0.03,
  };

  static String path(Prop p, int variant) {
    final List<String> f = files[p]!;
    return 'assets/models/nature/${f[variant % f.length]}.glb';
  }

  static List<String> all() => <String>[
        for (final Prop p in Prop.values)
          for (int i = 0; i < files[p]!.length; i++) path(p, i),
      ];
}
