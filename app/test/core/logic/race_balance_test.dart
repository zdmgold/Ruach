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
String _run(Track track, int seed, {required bool engaged}) {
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
  int off = 0;
  int lastOff = 0;
  final List<String> events = <String>[];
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
    if (sim.phase == RacePhase.racing && !sim.player.projection.onTrack) {
      off++;
      if (events.length < 4 && (events.isEmpty || ticks - lastOff > 30)) {
        final RaceCar p = sim.player;
        events.add('[t${ticks ~/ 60} d${p.projection.distance.round()} lat${p.projection.lateral.toStringAsFixed(1)}/${p.projection.halfWidth.toStringAsFixed(1)} v${p.state.forwardSpeed.round()}${p.boosting ? 'B' : ''}]');
      }
      lastOff = ticks;
    }
  }
  final List<RacerStanding> st = sim.standings();
  final RacerStanding me = st.firstWhere((RacerStanding s) => s.isPlayer);
  final String gaps = sim.cars.where((RaceCar c) => !c.isPlayer).map((RaceCar c) => (c.progress - sim.player.progress).round()).join(',');
  final String times = st.map((RacerStanding s) => '${s.isPlayer ? '*' : ''}${s.totalTime.inSeconds}${s.finished ? '' : 'x'}').join(' ');
  return 'pos ${me.position} off $off ${events.join('')} times $times gaps $gaps';
}

void main() {
  test('balance report: idle versus engaged finishing places', () {
    for (final int n in <int>[0, 3, 7, 10, 13, 15]) {
      final Track track = TrackCatalog.journey[n];
      for (final bool engaged in <bool>[false, true]) {
        // ignore: avoid_print
        print('BALANCE track ${track.number} ${engaged ? 'engaged' : 'idle   '} ${_run(track, 1, engaged: engaged)}');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
