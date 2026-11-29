import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:ruach/core/logic/boost_orbs.dart';
import 'package:ruach/core/logic/race_rules.dart';
import 'package:ruach/core/logic/track_geometry.dart';
import 'package:ruach/core/models/vec2.dart';
import 'package:ruach/providers/race_provider.dart';
import 'package:ruach/theme/tokens.dart';

/// Draws the boost orbs the player has not yet taken this lap: bright,
/// pulsing discs with a white shine, so they are easy to spot and steer to.
final class OrbsLayer extends Component {
  OrbsLayer({required this.race});

  final RaceProvider race;
  double _t = 0;

  /// Orbs farther than this from the player (metres) are not drawn.
  static const double drawRange = 160;

  @override
  void update(double dt) {
    _t += dt;
  }

  @override
  void render(Canvas canvas) {
    final RaceSimulation? sim = race.simulation;
    if (sim == null || sim.orbs.isEmpty) return;
    final TrackGeometry g = sim.geometry;
    final double here = sim.player.projection.distance;
    final Paint glow = Paint()..color = WorldColors.orbGlow;
    final Paint core = Paint()..color = WorldColors.orbCore;
    final Paint shine = Paint()..color = const Color(0xFFFFFFFF);
    final Paint edge = Paint()
      ..color = WorldColors.carOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.18;
    for (int i = 0; i < sim.orbs.length; i++) {
      final BoostOrb orb = sim.orbs[i];
      double ahead = (orb.distance - here) % g.length;
      if (ahead > g.length / 2) ahead -= g.length;
      if (ahead.abs() > drawRange || !sim.orbAvailable(i)) continue;
      final Vec2 side = g.tangentAt(orb.distance).perpendicular;
      final Vec2 p = g.positionAt(orb.distance) + side * orb.lateral;
      final double pulse = 1 + 0.12 * math.sin(_t * 6 + i);
      final Offset o = Offset(p.x, p.y);
      canvas.drawCircle(o, 1.9 * pulse, glow);
      canvas.drawCircle(o, 1.05 * pulse, core);
      canvas.drawCircle(o, 1.05 * pulse, edge);
      canvas.drawCircle(o.translate(-0.3, -0.3), 0.3, shine);
    }
  }
}
