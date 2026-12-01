import 'package:ruach/core/logic/seeded_rng.dart';
import 'package:ruach/core/logic/track_geometry.dart';
import 'package:ruach/core/models/track.dart';

/// One glowing orb on the road. Driving through it fills the player's boost
/// bar. [distance] is metres from the start line along the lap; [lateral] is
/// metres from the centreline, positive to the right.
final class BoostOrb {
  const BoostOrb({required this.distance, required this.lateral});

  final double distance;
  final double lateral;
}

/// Where the orbs are. They come in short lines of three, one line to a
/// lane, so steering left or right to a line collects all three. Worked out
/// from the track alone, so every race on a track has the same ones. They
/// come back on every lap.
abstract final class BoostOrbs {
  /// Segments of boost one orb gives (a full bar is three segments).
  static const double value = 0.17;

  /// Metres between the orbs of one line.
  static const double spacing = 8;

  /// How close along the road and across it a car must be to take an orb.
  static const double alongReach = 2.5;
  static const double acrossReach = 2.2;

  /// The player's pull is wider, so staying on the road takes most drops.
  static const double playerAcrossReach = 4.0;

  static List<BoostOrb> forTrack(Track track, TrackGeometry geometry) {
    final double lap = geometry.length;
    final int lines = (lap / 85).floor();
    final SeededRng rng = SeededRng(track.number * 53 + (track.variant == TrackVariant.now ? 1 : 0))
        .fork('orbs:${track.id}');
    final double first = 45;
    final double step = (lap - 90) / lines;
    final List<BoostOrb> orbs = <BoostOrb>[];
    for (int i = 0; i < lines; i++) {
      final double start = first + step * i;
      final double lane = (rng.nextInt(3) - 1) * 0.5;
      for (int k = 0; k < 3; k++) {
        final double d = start + k * spacing;
        orbs.add(BoostOrb(distance: d, lateral: lane * geometry.widthAt(d) / 2));
      }
    }
    return List<BoostOrb>.unmodifiable(orbs);
  }

  /// Whether a car at [distance] and [lateral] takes [orb].
  static bool hit(BoostOrb orb, double distance, double lateral, double lap, {double across = acrossReach}) {
    double along = (distance - orb.distance).abs();
    if (along > lap / 2) along = lap - along;
    return along <= alongReach && (lateral - orb.lateral).abs() <= across;
  }
}
