import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/catalog/vehicles.dart';
import 'package:ruach/core/logic/vehicle_stats.dart';
import 'package:ruach/core/models/vehicle.dart';

void main() {
  VehicleStats of(Vehicle v) => VehicleStats.of(v, VehicleCatalog.all);

  test('every stat is one to five pips', () {
    for (final Vehicle v in VehicleCatalog.all) {
      final VehicleStats s = of(v);
      for (final int pips in <int>[s.speed, s.handling, s.boost]) {
        expect(pips, inInclusiveRange(1, VehicleStats.maxPips), reason: v.id);
      }
    }
  });

  test('the best vehicle at each stat has five pips and the worst has one', () {
    final List<VehicleStats> all = VehicleCatalog.all.map(of).toList();
    for (final int Function(VehicleStats) pick in <int Function(VehicleStats)>[
      (VehicleStats s) => s.speed,
      (VehicleStats s) => s.handling,
      (VehicleStats s) => s.boost,
    ]) {
      final List<int> values = all.map(pick).toList();
      expect(values.reduce((int a, int b) => a > b ? a : b), VehicleStats.maxPips);
      expect(values.reduce((int a, int b) => a < b ? a : b), 1);
    }
  });

  test('the vehicles do not all read alike', () {
    final Set<(int, int, int)> looks = <(int, int, int)>{
      for (final Vehicle v in VehicleCatalog.all) (of(v).speed, of(v).handling, of(v).boost),
    };
    expect(looks.length, VehicleCatalog.all.length, reason: 'each vehicle has its own profile');
  });

  test('the roadster is faster than the war chariot, which boosts longest', () {
    expect(of(VehicleCatalog.roadster).speed, greaterThan(of(VehicleCatalog.heavyChariot).speed));
    expect(of(VehicleCatalog.heavyChariot).boost, greaterThan(of(VehicleCatalog.hatch).boost));
  });
}
