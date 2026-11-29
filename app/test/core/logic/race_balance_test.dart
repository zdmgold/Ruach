import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/catalog/rivals.dart';
import 'package:ruach/core/catalog/tracks.dart';
import 'package:ruach/core/catalog/vehicles.dart';
import 'package:ruach/core/logic/ai_driver.dart';
import 'package:ruach/core/logic/boost_orbs.dart';
import 'package:ruach/core/logic/drive_assist.dart';
import 'package:ruach/core/logic/mode_rules.dart';
import 'package:ruach/core/logic/race_rules.dart';
import 'package:ruach/core/models/drive_input.dart';
import 'package:ruach/core/models/race_config.dart';
import 'package:ruach/core/models/race_result.dart';
import 'package:ruach/core/models/track.dart';

/// Finishing place of the player on [track] for [seed]. An idle player only
/// holds the throttle; an engaged one steers into the orbs and boosts when
/// the meter is full.
int _place(Track track, int seed, {required bool engaged}) {
  final RaceConfig config = ModeRules.build(
    mode: RaceMode.journey,
    track: track,
    vehicle: VehicleCatalog.journeyDefault(track),
    roster: RivalCatalog.all,
    seed: seed,
  );
  final RaceSimulation sim = RaceSimulation(
    config: config,
    controllers: AiDriver.forRace(config),
    assist: const PlayerAssist(),
    boostPads: true,
    boostOrbs: true,
  );
  int ticks = 0;
  while (sim.phase != RacePhase.finished && ticks < 60 * 500) {
    double steer = 0;
    if (engaged) {
      final double here = sim.player.projection.distance;
      for (int i = 0; i < sim.orbs.length; i++) {
        final BoostOrb orb = sim.orbs[i];
        final double ahead = (orb.distance - here) % sim.geometry.length;
        if (ahead < 40 && sim.orbAvailable(i)) {
          steer = ((orb.lateral - sim.player.projection.lateral) * 0.25).clamp(-0.6, 0.6).toDouble();
          break;
        }
      }
    }
    sim.step(DriveInput(steer: steer, throttle: 1, boost: engaged && sim.player.meter.canSpend));
    ticks++;
  }
  return sim.standings().firstWhere((RacerStanding s) => s.isPlayer).position;
}

void main() {
  test('balance report: idle versus engaged finishing places', () {
    final List<int> numbers = <int>[0, 3, 7, 10, 13, 15];
    int idleTotal = 0;
    int engagedTotal = 0;
    int count = 0;
    for (final int n in numbers) {
      final Track track = TrackCatalog.journey[n];
      final List<String> idle = <String>[];
      final List<String> engaged = <String>[];
      for (int seed = 1; seed <= 3; seed++) {
        final int i = _place(track, seed, engaged: false);
        final int e = _place(track, seed, engaged: true);
        idle.add('$i');
        engaged.add('$e');
        idleTotal += i;
        engagedTotal += e;
        count++;
      }
      // ignore: avoid_print
      print('BALANCE track ${track.number}: idle ${idle.join(',')}  engaged ${engaged.join(',')}');
    }
    // ignore: avoid_print
    print('BALANCE average idle ${idleTotal / count}  engaged ${engagedTotal / count}');
    expect(engagedTotal, lessThanOrEqualTo(idleTotal));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
