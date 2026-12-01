import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/logic/ai_driver.dart';
import 'package:ruach/core/logic/race_rules.dart';
import 'package:ruach/core/models/power_ups.dart';
import 'package:ruach/core/models/race_config.dart';

import '../logic/test_support.dart';

RaceSimulation _sim(PowerUps powerUps) {
  final RaceConfig config = testConfig(rivals: 3);
  return RaceSimulation(config: config, controllers: AiDriver.forRace(config), powerUps: powerUps);
}

void main() {
  group('PowerUps', () {
    test('levels add up with no cap', () {
      final PowerUps p = PowerUps.none.add(turbo: 1).add(turbo: 1).add(fastFill: 3).add(goldRush: 1);
      expect(p.turbo, 2);
      expect(p.startingBoost, 2.0);
      expect(p.fillMultiplier, closeTo(1.9, 1e-9));
      expect(p.pointsMultiplier, 2);
      expect(p.isNone, isFalse);
      expect(PowerUps.none.isNone, isTrue);
    });

    test('only modes with rivals allow them', () {
      expect(PowerUps.allowedIn(RaceMode.journey), isTrue);
      expect(PowerUps.allowedIn(RaceMode.quickRace), isTrue);
      expect(PowerUps.allowedIn(RaceMode.elimination), isTrue);
      expect(PowerUps.allowedIn(RaceMode.dailyRun), isFalse);
      expect(PowerUps.allowedIn(RaceMode.weeklyCircuit), isFalse);
      expect(PowerUps.allowedIn(RaceMode.timeTrial), isFalse);
      expect(PowerUps.allowedIn(RaceMode.escapeRun), isFalse);
    });
  });

  group('in a race', () {
    test('Turbo start gives the player boost and the rivals none', () {
      final RaceSimulation sim = _sim(const PowerUps(turbo: 1));
      expect(sim.player.meter.fill, closeTo(1.0, 1e-9));
      for (final RaceCar car in sim.cars.where((RaceCar c) => !c.isPlayer)) {
        expect(car.meter.fill, 0, reason: 'rival ${car.index}');
      }
    });

    test('Fast fill speeds only the player meter', () {
      final RaceSimulation sim = _sim(const PowerUps(fastFill: 2));
      expect(sim.player.tuning.meterFillMultiplier, closeTo(1.6, 1e-9));
      for (final RaceCar car in sim.cars.where((RaceCar c) => !c.isPlayer)) {
        expect(car.tuning.meterFillMultiplier, 1);
      }
    });

    test('without power-ups nobody starts with boost', () {
      final RaceSimulation sim = _sim(PowerUps.none);
      for (final RaceCar car in sim.cars) {
        expect(car.meter.fill, 0);
      }
    });

    test('the player starts mid-grid', () {
      final RaceSimulation sim = _sim(PowerUps.none);
      final double mine = sim.player.projection.distance;
      final int ahead = sim.cars.where((RaceCar c) => !c.isPlayer && c.projection.distance > mine).length;
      expect(ahead, greaterThan(0));
      expect(sim.cars.length - 1 - ahead, greaterThan(0));
    });
  });
}
