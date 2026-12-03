import 'dart:math' as math;

import 'package:ruach/core/logic/numeric.dart';
import 'package:ruach/core/models/vec2.dart';

/// A point in the scene: x and z are the simulation's x and y, y is up.
typedef ScenePoint = (double x, double y, double z);

/// The 3D follow camera for portrait play: behind and above the player, looking a little ahead
/// and pulling back as speed and boost rise. Pure maths, tested without a
/// screen. The 2D `CameraRig` it replaces is deleted once 3D takes over.
final class ChaseCamera {
  ChaseCamera({
    this.distance = 11,
    this.height = 5.5,
    this.lookAhead = 6,
    this.speedLook = 4,
    this.fullSpeed = 60,
    this.speedPull = 4,
    this.boostPull = 3,
  });

  /// Metres behind the player at rest.
  final double distance;

  /// Metres above the road.
  final double height;

  /// Metres ahead of the player the camera aims at. In portrait this puts the
  /// car about two thirds of the way down the screen, above the controls.
  final double lookAhead;

  /// Extra metres of look-ahead at full speed (the eye also pulls back).
  final double speedLook;

  /// Speed (m/s) that counts as full.
  final double fullSpeed;

  /// Extra metres behind at full speed.
  final double speedPull;

  /// Extra metres behind while boosting.
  final double boostPull;

  Vec2 _position = Vec2.zero;
  double _heading = 0;
  double _speedFrac = 0;
  double _boost = 0;

  static const double _followRate = 9;
  static const double _turnRate = 5;

  /// 0 to 1: how strongly the boost shows, for field-of-view effects.
  double get boostAmount => _boost;

  void snapTo({required Vec2 position, required double heading}) {
    _position = position;
    _heading = heading;
    _speedFrac = 0;
    _boost = 0;
  }

  void update(
    double dt, {
    required Vec2 position,
    required double heading,
    required double speed,
    bool boosting = false,
  }) {
    _position = _position.lerp(position, _alpha(_followRate, dt));
    _heading = wrapAngle(_heading + wrapAngle(heading - _heading) * _alpha(_turnRate, dt));
    _speedFrac += (clampDouble(speed / fullSpeed, 0, 1) - _speedFrac) * _alpha(3, dt);
    _boost += ((boosting ? 1.0 : 0.0) - _boost) * _alpha(boosting ? 8 : 2.5, dt);
  }

  ScenePoint get eye {
    final Vec2 back = Vec2.fromAngle(_heading) * -(distance + speedPull * _speedFrac + boostPull * _boost);
    return (_position.x + back.x, height + 0.8 * _speedFrac, _position.y + back.y);
  }

  ScenePoint get target {
    final Vec2 ahead = _position + Vec2.fromAngle(_heading) * (lookAhead + speedLook * _speedFrac);
    return (ahead.x, 0.8, ahead.y);
  }

  static double _alpha(double rate, double dt) => 1 - math.exp(-rate * math.max(0, dt));
}
