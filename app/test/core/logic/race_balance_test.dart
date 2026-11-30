import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/catalog/rivals.dart';
import 'package:ruach/core/catalog/tracks.dart';
import 'package:ruach/core/catalog/vehicles.dart';
import 'package:ruach/core/logic/ai_driver.dart';
import 'package:ruach/core/logic/boost_orbs.dart';
import 'package:ruach/core/logic/drive_assist.dart';
import 'package:ruach/core/logic/mode_rules.dart';
import 'package:ruach/core/logic/numeric.dart';
import 'package:ruach/core/logic/race_rules.dart';
import 'package:ruach/core/models/drive_input.dart';
import 'package:ruach/core/models/race_config.dart';
import 'package:ruach/core/models/race_result.dart';
import 'package:ruach/core/models/track.dart';
import 'package:ruach/core/models/vec2.dart';

/// Finishing place of the player on [track] for [seed]. A lazy player only
/// taps boost when it is ready; an engaged one steers into the orbs and boosts when
/// the meter is full.
(int, String) _run(Track track, int seed, {required bool engaged}) {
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
  final List<int> rivalOff = List<int>.filled(sim.cars.length, 0);
  final List<double> rivalSpeed = List<double>.filled(sim.cars.length, 0);
  int racingTicks = 0;
  final List<String> events = <String>[];
  while (sim.phase != RacePhase.finished && ticks < 60 * 500) {
    double steer = 0;
    if (engaged) {
      final double here = sim.player.projection.distance;
      for (int i = 0; i < sim.orbs.length; i++) {
        final BoostOrb orb = sim.orbs[i];
        final double ahead = (orb.distance - here) % sim.geometry.length;
        if (ahead < 40 && sim.orbAvailable(i)) {
          final Vec2 at = sim.geometry.positionAt(orb.distance) +
              sim.geometry.tangentAt(orb.distance).perpendicular * orb.lateral;
          final double error = wrapAngle((at - sim.player.state.position).angle - sim.player.state.heading);
          steer = clampDouble(error * 2.5, -1, 1);
          break;
        }
      }
    }
    sim.step(DriveInput(steer: steer, throttle: 1, boost: sim.player.meter.canSpend));
    ticks++;
    if (sim.phase == RacePhase.racing) {
      racingTicks++;
      for (int i = 0; i < sim.cars.length; i++) {
        if (!sim.cars[i].projection.onTrack) rivalOff[i]++;
        rivalSpeed[i] += sim.cars[i].state.forwardSpeed;
      }
    }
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
  return (me.position, 'pos ${me.position} off $off ${events.join('')} times $times gaps $gaps rivalOff ${rivalOff.join(',')} avgSpeed ${rivalSpeed.map((double v) => (v / racingTicks).round()).join(',')}');
}

void main() {
  test('a player who only taps boost lands mid-pack, never far ahead and never left behind', () {
    int total = 0;
    int count = 0;
    for (final int n in <int>[0, 3, 7, 10, 13, 15]) {
      final Track track = TrackCatalog.journey[n];
      final (int idlePlace, String idleText) = _run(track, 1, engaged: false);
      final (int _, String engagedText) = _run(track, 1, engaged: true);
      // ignore: avoid_print
      print('BALANCE track ${track.number} idle $idleText');
      // ignore: avoid_print
      print('BALANCE track ${track.number} engaged $engagedText');
      total += idlePlace;
      count++;
    }
    final double average = total / count;
    // ignore: avoid_print
    print('BALANCE average idle place $average');
    expect(average, inInclusiveRange(2.5, 5.5));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
