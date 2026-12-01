import 'dart:math' as math;

import 'package:ruach/core/logic/boost_orbs.dart';
import 'package:ruach/core/logic/car_physics.dart';
import 'package:ruach/core/logic/numeric.dart';
import 'package:ruach/core/logic/race_rules.dart';
import 'package:ruach/core/models/drive_input.dart';
import 'package:ruach/core/models/vec2.dart';

/// Makes the player's car easy to drive, like the "smart steering" of the
/// popular kart games: the player steers directly with a finger, and the help
/// keeps the car on the road (it takes over near the edge), follows the road
/// by itself when no finger is down, slows for sharp corners and gives the
/// car extra grip. Boost and any brake the player asks for pass straight
/// through.
///
/// Only the player's car uses it, and only in the app: the rules tests drive
/// the car directly.
final class PlayerAssist {
  const PlayerAssist({
    this.edgeStart = 0.7,
    this.cornerUse = 0.8,
    this.gripBonus = 1.25,
  });

  /// Where the road-edge help starts to take over, as a share of half the
  /// road from the centreline.
  final double edgeStart;

  /// Steering smaller than this counts as no touch.
  static const double steerThreshold = 0.05;

  /// How much of the sideways grip the automatic braking plans to use.
  final double cornerUse;

  /// Extra grip given to the player's car so a slide is rare and short.
  final double gripBonus;

  /// [tuning] with the extra grip, steadiness and recovery the assist adds.
  CarTuning stabilise(CarTuning tuning) => CarTuning(
        topSpeedMultiplier: tuning.topSpeedMultiplier,
        gripMultiplier: tuning.gripMultiplier * gripBonus,
        steadiness: math.max(tuning.steadiness, 0.5),
        recovery: math.max(tuning.recovery, 0.5),
        meterFillMultiplier: tuning.meterFillMultiplier,
      );

  /// The nearest drop the player has not taken, between 3 and 70 m ahead.
  static BoostOrb? _nextOrb(RaceSimulation race, double distance) {
    BoostOrb? best;
    double nearest = 70;
    final double lap = race.geometry.length;
    for (int i = 0; i < race.orbs.length; i++) {
      final BoostOrb orb = race.orbs[i];
      final double ahead = (orb.distance - distance) % lap;
      if (ahead > 3 && ahead < nearest && race.orbAvailable(i)) {
        best = orb;
        nearest = ahead;
      }
    }
    return best;
  }

  /// The input the car really gets for what the player asked for.
  DriveInput apply(RaceSimulation race, RaceCar car, DriveInput input) {
    final double speed = car.state.forwardSpeed;
    final double distance = car.projection.distance;
    final double halfWidth = car.projection.halfWidth;

    // Steering. A finger on the screen steers the car directly. Close to the
    // edge of the road the help takes over, so the car never leaves it; with
    // no finger down the car follows the road in the lane it is in.
    final double limit = math.max(0.5, halfWidth - 1.6);
    final double lateral = car.projection.lateral;
    final double toward = (input.steer.abs() > steerThreshold) ? input.steer : 0;
    final double look = 10 + speed * 0.5;
    // With no finger down the car also drifts gently back towards the middle.
    final double lane = car.projection.onTrack ? clampDouble(lateral, -limit, limit) * 0.6 : 0;
    final Vec2 tangent = race.geometry.tangentAt(distance + look);
    final Vec2 target;
    final BoostOrb? next = toward == 0 ? _nextOrb(race, distance) : null;
    if (next != null) {
      // With no finger down the car steers into the next drops by itself.
      final double at = clampDouble(next.lateral, -limit, limit);
      target = race.geometry.positionAt(next.distance) + race.geometry.tangentAt(next.distance).perpendicular * at;
    } else {
      target = race.geometry.positionAt(distance + look) + tangent.perpendicular * lane;
    }
    final double error = wrapAngle((target - car.state.position).angle - car.state.heading);
    final double follow = clampDouble(error * 2.2, -1, 1);
    double steer;
    double guarding = 0;
    if (toward == 0) {
      steer = follow;
    } else {
      // How close to the edge the car is, from 0 (comfortable) to 1 (at it).
      final double edge = clampDouble((lateral.abs() - edgeStart * halfWidth) / ((1 - edgeStart) * halfWidth), 0, 1);
      final bool outward = toward.sign == lateral.sign || !car.projection.onTrack;
      // Turning further away from the way the road runs is also held back, so
      // a finger held over cannot spin the car round.
      final double roadAngle = wrapAngle(race.geometry.tangentAt(distance).angle - car.state.heading);
      final bool awayFromRoad = toward.sign == -roadAngle.sign;
      final double spin = awayFromRoad ? clampDouble((roadAngle.abs() - 0.3) / 0.3, 0, 1) : 0;
      final double w = math.max(outward ? clampDouble(edge * 4, 0, 1) : 0, spin);
      // The guard aims back inside the comfortable part of the road.
      final double inner = edgeStart * halfWidth;
      final double guardLane = car.projection.onTrack ? clampDouble(lateral, -inner, inner) : 0;
      final Vec2 guardTarget = race.geometry.positionAt(distance + look) + tangent.perpendicular * guardLane;
      final double guardError = wrapAngle((guardTarget - car.state.position).angle - car.state.heading);
      final double guard = clampDouble(guardError * 2.2, -1, 1);
      guarding = w;
      steer = input.steer * (1 - w) + guard * w;
    }
    steer = clampDouble(steer, -1, 1);

    // Speed: lift and brake for the corner ahead.
    final double grip = car.vehicle.grip * car.tuning.gripMultiplier;
    final double lateralLimit = CarPhysics.lateralAcceleration * grip * cornerUse;
    final double span = 20 + speed * 1.2;
    final double turn = race.geometry.curvatureAhead(distance, span).abs();
    final double radius = turn < 0.02 ? 2000 : span / turn;
    final double wanted = math.sqrt(lateralLimit * radius);
    double throttle = guarding > 0.3 ? input.throttle * 0.4 : input.throttle;
    double brake = input.brake;
    // During a boost only a genuinely sharp corner makes the help brake, so
    // the surge is never taken away on an ordinary bend.
    final double tolerance = car.boosting ? 1.15 : 1.03;
    if (speed > wanted * tolerance) {
      throttle = 0;
      final double need = clampDouble((speed - wanted) / 6, 0.2, 1);
      // A drift-capable car slides when it brakes hard in a turn; it only
      // lifts and brakes lightly so the assist never throws it sideways.
      brake = math.max(brake, car.vehicle.canDrift ? math.min(need, 0.1) : need);
    }
    // Close to the edge at speed the help also eases off, boost or not.
    if (guarding > 0.6 && speed > wanted * 0.9) brake = math.max(brake, car.vehicle.canDrift ? 0.1 : 0.4);
    return DriveInput(steer: steer, throttle: throttle, brake: brake, boost: input.boost);
  }
}
