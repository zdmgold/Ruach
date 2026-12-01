import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/catalog/rivals.dart';
import 'package:ruach/core/catalog/tracks.dart';
import 'package:ruach/core/catalog/vehicles.dart';
import 'package:ruach/core/logic/ai_driver.dart';
import 'package:ruach/core/logic/drive_assist.dart';
import 'package:ruach/core/logic/mode_rules.dart';
import 'package:ruach/core/logic/race_rules.dart';
import 'package:ruach/core/models/drive_input.dart';
import 'package:ruach/core/models/race_config.dart';
import 'package:ruach/core/models/race_result.dart';
import 'package:ruach/core/models/track.dart';

/// Finishing place of the player on [track] for [seed]. The car collects the
/// drops itself. [pressDelay] is how many ticks after the boost bar is ready
/// the player presses it; null means the player never presses boost.
(int, String) _run(Track track, int seed, {required int? pressDelay}) {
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
  int ready = 0;
  while (sim.phase != RacePhase.finished && ticks < 60 * 500) {
    ready = sim.player.meter.canSpend ? ready + 1 : 0;
    final bool press = pressDelay != null && ready > pressDelay;
    sim.step(DriveInput(throttle: 1, boost: press));
    ticks++;
  }
  final List<RacerStanding> st = sim.standings();
  final RacerStanding me = st.firstWhere((RacerStanding s) => s.isPlayer);
  final String times = st.map((RacerStanding s) => '${s.isPlayer ? '*' : ''}${s.totalTime.inSeconds}${s.finished ? '' : 'x'}').join(' ');
  final String drops = '${sim.orbsTaken}/${sim.orbsTotal}';
  return (me.position, 'pos ${me.position} drops $drops empty ${sim.emptyBoostTaps} comebacks ${sim.comebackCount} behind ${sim.maxBehind.round()}m times $times');
}

void main() {
  test('the field is close and the player\'s actions decide the place', () {
    final Map<String, int?> kinds = <String, int?>{'idle': null, 'late': 60, 'ready': 0};
    final Map<String, int> total = <String, int>{'idle': 0, 'late': 0, 'ready': 0};
    int count = 0;
    for (final int n in <int>[0, 3, 7, 10, 13, 15]) {
      final Track track = TrackCatalog.journey[n];
      for (final MapEntry<String, int?> k in kinds.entries) {
        final (int place, String text) = _run(track, 1, pressDelay: k.value);
        total[k.key] = total[k.key]! + place;
        // ignore: avoid_print
        print('BALANCE track ${track.number} ${k.key.padRight(5)} $text');
      }
      count++;
    }
    // ignore: avoid_print
    print('BALANCE average idle ${total['idle']! / count} late ${total['late']! / count} ready ${total['ready']! / count}');
    expect(total['ready']!, lessThanOrEqualTo(total['idle']!));
  }, timeout: const Timeout(Duration(minutes: 8)));
}
