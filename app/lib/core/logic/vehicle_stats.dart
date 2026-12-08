import 'package:ruach/core/models/vehicle.dart';

/// What a vehicle is like, as one to five pips, for the vehicle picker.
///
/// Each stat is spread across the vehicles on offer, so the best vehicle at
/// something gets five pips and the worst one pip. Speed blends top speed and
/// acceleration; handling is steering times grip; boost is how long and how
/// strong the surge is.
final class VehicleStats {
  const VehicleStats({required this.speed, required this.handling, required this.boost});

  static const int maxPips = 5;

  final int speed;
  final int handling;
  final int boost;

  static VehicleStats of(Vehicle v, Iterable<Vehicle> all) {
    final List<Vehicle> field = all.toList();
    return VehicleStats(
      speed: _pips(v, field, _speed),
      handling: _pips(v, field, _handling),
      boost: _pips(v, field, _boost),
    );
  }

  static double _speed(Vehicle v) => v.maxSpeed * 0.6 + v.acceleration * 1.2;
  static double _handling(Vehicle v) => v.steerRate * v.grip;
  static double _boost(Vehicle v) => v.boost.durationSeconds * v.boost.topSpeedMultiplier;

  static int _pips(Vehicle v, List<Vehicle> field, double Function(Vehicle) of) {
    double low = of(field.first);
    double high = low;
    for (final Vehicle o in field) {
      final double x = of(o);
      if (x < low) low = x;
      if (x > high) high = x;
    }
    if (high - low < 1e-9) return 3;
    return 1 + ((of(v) - low) / (high - low) * (maxPips - 1)).round();
  }
}
