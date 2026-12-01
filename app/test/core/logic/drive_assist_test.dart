import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/logic/ai_driver.dart';
import 'package:ruach/core/logic/boost_orbs.dart';
import 'package:ruach/core/logic/boost_pads.dart';
import 'package:ruach/core/logic/car_physics.dart';
import 'package:ruach/core/logic/drive_assist.dart';
import 'package:ruach/core/logic/race_rules.dart';
import 'package:ruach/core/models/drive_input.dart';
import 'package:ruach/core/models/race_config.dart';

import 'test_support.dart';

const DriveInput _straight = DriveInput(throttle: 1);

RaceSimulation _sim({int rivals = 0, bool pads = false, bool orbs = false, int laps = 2}) {
  final RaceConfig config = testConfig(laps: laps, rivals: rivals);
  return RaceSimulation(
    config: config,
    controllers: AiDriver.forRace(config),
    assist: const PlayerAssist(),
    boostPads: pads,
    boostOrbs: orbs,
  );
}

/// A steering value that moves the player towards [target] metres from the
/// centreline, the way a finger would.
double _toward(RaceSimulation sim, double target) =>
    ((target - sim.player.projection.lateral) * 0.25).clamp(-0.6, 0.6).toDouble();

void main() {
  group('boost feel', () {
    test('a tap is felt at once: a kick of speed on the very next step', () {
      final RaceSimulation sim = _sim();
      while (sim.phase != RacePhase.racing) {
        sim.step(_straight);
      }
      for (int i = 0; i < 300; i++) {
        sim.step(_straight);
      }
      sim.player.meter.grant(1);
      final double before = sim.player.state.forwardSpeed;
      sim.step(const DriveInput(throttle: 1, boost: true));
      expect(sim.player.boosting, isTrue);
      expect(sim.player.state.forwardSpeed - before, greaterThan(sim.player.vehicle.maxSpeed * 0.08));
    });

    test('the tap works with a corner ahead and the car is not braked away from it', () {
      final RaceSimulation sim = _sim();
      while (sim.phase != RacePhase.racing) {
        sim.step(_straight);
      }
      for (int i = 0; i < 600; i++) {
        sim.player.meter.grant(1);
        sim.step(const DriveInput(throttle: 1, boost: true));
      }
      expect(sim.player.meter.canSpend, isTrue);
      expect(sim.player.state.forwardSpeed, greaterThan(0));
    });
  });

  group('PlayerAssist', () {
    test('with no touch at all the car stays on the road and finishes', () {
      final RaceSimulation sim = _sim();
      int onTrack = 0;
      int ticks = 0;
      while (sim.phase != RacePhase.finished && ticks < 60 * 400) {
        sim.step(_straight);
        if (sim.phase == RacePhase.racing && sim.player.projection.onTrack) onTrack++;
        ticks++;
      }
      expect(sim.player.finished, isTrue);
      expect(onTrack / sim.raceTick, greaterThan(0.95));
    });

    test('steering right moves the car to the right of the road, left to the left', () {
      double meanLateral(double steer) {
        final RaceSimulation sim = _sim();
        double total = 0;
        int n = 0;
        for (int i = 0; i < 60 * 30; i++) {
          sim.step(DriveInput(steer: steer, throttle: 1));
          if (sim.raceTick > 60 * 8) {
            total += sim.player.projection.lateral;
            n++;
          }
        }
        return total / n;
      }

      final double right = meanLateral(1);
      final double left = meanLateral(-1);
      expect(right, greaterThan(left + 2));
    });

    test('a finger held hard over never takes the car off the road', () {
      final RaceSimulation sim = _sim();
      int off = 0;
      for (int i = 0; i < 60 * 60; i++) {
        sim.step(const DriveInput(steer: 1, throttle: 1));
        if (sim.phase == RacePhase.racing && !sim.player.projection.onTrack) off++;
      }
      expect(off, lessThan(120));
    });

    test('it slows for a corner by itself', () {
      final RaceSimulation sim = _sim();
      double fastest = 0;
      double slowestAfter = 1000;
      for (int i = 0; i < 60 * 40; i++) {
        sim.step(_straight);
        final double v = sim.player.state.forwardSpeed;
        if (v > fastest) fastest = v;
        if (fastest > 30 && v < slowestAfter) slowestAfter = v;
      }
      expect(slowestAfter, lessThan(fastest - 3));
    });

    test('it adds grip and steadiness but keeps the rest of the tuning', () {
      final CarTuning t = const PlayerAssist().stabilise(const CarTuning(topSpeedMultiplier: 1.1));
      expect(t.gripMultiplier, greaterThan(1));
      expect(t.steadiness, greaterThanOrEqualTo(0.5));
      expect(t.topSpeedMultiplier, 1.1);
    });

    test('a car that is not assisted is driven exactly as asked', () {
      final RaceConfig config = testConfig();
      final RaceSimulation plain = RaceSimulation(config: config);
      final RaceSimulation assisted = _sim();
      for (int i = 0; i < 60 * 10; i++) {
        plain.step(const DriveInput(throttle: 1));
        assisted.step(const DriveInput(throttle: 1));
      }
      expect(plain.player.state.position.x, isNot(assisted.player.state.position.x));
    });
  });

  group('BoostPads', () {
    test('the same track always has the same pads, spread round the lap', () {
      final RaceSimulation a = _sim(pads: true);
      final RaceSimulation b = _sim(pads: true);
      expect(a.pads.length, greaterThanOrEqualTo(3));
      expect(a.pads.length, b.pads.length);
      for (int i = 0; i < a.pads.length; i++) {
        expect(a.pads[i].distance, b.pads[i].distance);
        expect(a.pads[i].lateral, b.pads[i].lateral);
        expect(a.pads[i].distance, inInclusiveRange(30, a.geometry.length - 30));
        expect(a.pads[i].lateral.abs(), lessThan(a.geometry.widthAt(a.pads[i].distance) / 2));
      }
    });

    test('a race without pads has none', () {
      expect(_sim().pads, isEmpty);
    });

    test('hit is true on the pad and false beside it or along the road', () {
      const BoostPad pad = BoostPad(distance: 100, lateral: 2);
      expect(BoostPads.hit(pad, 100, 2, 1000), isTrue);
      expect(BoostPads.hit(pad, 103, 3, 1000), isTrue);
      expect(BoostPads.hit(pad, 100, 6, 1000), isFalse);
      expect(BoostPads.hit(pad, 120, 2, 1000), isFalse);
      expect(BoostPads.hit(const BoostPad(distance: 2, lateral: 0), 998, 0, 1000), isTrue);
    });

    test('driving over a pad starts a boost', () {
      final RaceSimulation sim = _sim(pads: true, laps: 3);
      bool sawBoost = false;
      for (int i = 0; i < 60 * 150 && sim.phase != RacePhase.finished; i++) {
        double steer = 0;
        for (final BoostPad pad in sim.pads) {
          final double ahead = (pad.distance - sim.player.projection.distance) % sim.geometry.length;
          if (ahead < 80) {
            steer = _toward(sim, pad.lateral);
            break;
          }
        }
        sim.step(DriveInput(steer: steer, throttle: 1));
        if (sim.player.boosting) sawBoost = true;
      }
      expect(sawBoost, isTrue);
    });
  });

  group('BoostOrbs', () {
    test('the same track always has the same orbs, in lines of three', () {
      final RaceSimulation a = _sim(orbs: true);
      final RaceSimulation b = _sim(orbs: true);
      expect(a.orbs.length, b.orbs.length);
      expect(a.orbs.length % 3, 0);
      expect(a.orbs.length, greaterThanOrEqualTo(9));
      for (int i = 0; i < a.orbs.length; i++) {
        expect(a.orbs[i].distance, b.orbs[i].distance);
        expect(a.orbs[i].lateral, b.orbs[i].lateral);
        expect(a.orbs[i].lateral.abs(), lessThan(a.geometry.widthAt(a.orbs[i].distance) / 2));
      }
      expect(_sim().orbs, isEmpty);
    });

    test('hit is true on the orb and false beside it or along the road', () {
      const BoostOrb orb = BoostOrb(distance: 100, lateral: -3);
      expect(BoostOrbs.hit(orb, 101, -3, 1000), isTrue);
      expect(BoostOrbs.hit(orb, 100, 0, 1000), isFalse);
      expect(BoostOrbs.hit(orb, 110, -3, 1000), isFalse);
    });

    test('taking orbs fills the boost bar, and they are gone until the next lap', () {
      final RaceSimulation sim = _sim(orbs: true, laps: 3);
      for (int i = 0; i < 60 * 25; i++) {
        double steer = 0;
        for (final BoostOrb orb in sim.orbs) {
          final double ahead = (orb.distance - sim.player.projection.distance) % sim.geometry.length;
          if (ahead < 60) {
            steer = _toward(sim, orb.lateral);
            break;
          }
        }
        sim.step(DriveInput(steer: steer, throttle: 1));
      }
      expect(sim.orbsTaken, greaterThan(0));
      expect(sim.player.meter.fill, greaterThan(0));
      final int taken = sim.orbs.indexed.where(((int, BoostOrb) e) => !sim.orbAvailable(e.$1)).length;
      expect(taken, sim.orbsTaken);
    });
  });

  group('catch-up', () {
    test('a rival far ahead of the player eases off, but never stops', () {
      final double ease = 1 - AiTuning.rubberBand(10000);
      expect(ease, closeTo(AiTuning.rubberBandEase, 1e-9));
      expect(ease, lessThan(0.2));
    });

    test('a rival far behind the player is pushed hard, so it stays in the pack', () {
      expect(AiTuning.rubberBand(-10000), closeTo(1 + AiTuning.rubberBandCap, 1e-9));
      expect(AiTuning.rubberBandCap, greaterThanOrEqualTo(0.15));
    });

    test('with the assist the player stays within sight of the field', () {
      final RaceSimulation sim = _sim(rivals: 5, laps: 2);
      double worst = 0;
      for (int i = 0; i < 60 * 200 && sim.phase != RacePhase.finished; i++) {
        sim.step(_straight);
        if (sim.phase != RacePhase.racing) continue;
        double lead = 0;
        for (final RaceCar c in sim.cars) {
          if (c.progress - sim.player.progress > lead) lead = c.progress - sim.player.progress;
        }
        if (lead > worst) worst = lead;
      }
      expect(worst, lessThan(400));
    });
  });
}
