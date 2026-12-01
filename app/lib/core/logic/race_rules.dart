import 'package:ruach/core/logic/boost_meter.dart';
import 'package:ruach/core/logic/boost_orbs.dart';
import 'package:ruach/core/logic/boost_pads.dart';
import 'package:ruach/core/logic/car_physics.dart';
import 'package:ruach/core/logic/drive_assist.dart';
import 'package:ruach/core/logic/lap_tracker.dart';
import 'package:ruach/core/logic/surface_model.dart';
import 'package:ruach/core/logic/track_geometry.dart';
import 'package:ruach/core/models/drive_input.dart';
import 'package:ruach/core/models/power_ups.dart';
import 'package:ruach/core/models/race_config.dart';
import 'package:ruach/core/models/race_result.dart';
import 'package:ruach/core/models/rival.dart';
import 'package:ruach/core/models/track.dart';
import 'package:ruach/core/models/vec2.dart';
import 'package:ruach/core/models/vehicle.dart';

/// Where a race is.
enum RacePhase { countdown, racing, finished }

/// Decides what a computer-driven car does each step. The rival AI
/// (`ai_driver.dart`) implements this; tests use simple ones.
abstract interface class CarController {
  DriveInput drive(RaceSimulation race, RaceCar car);
}

/// One car in a race, with everything the rules track about it. Fields are
/// public so the AI and the renderer can read them; only [RaceSimulation]
/// changes them.
final class RaceCar {
  RaceCar._({
    required this.index,
    required this.id,
    required this.isPlayer,
    required this.vehicle,
    required this.tuning,
    required this.state,
    required this.tracker,
    required this.meter,
    required this.projection,
    this.rival,
  });

  /// 0 for the player, 1 and up for rivals.
  final int index;
  final String id;
  final bool isPlayer;
  final Rival? rival;
  final Vehicle vehicle;
  final CarTuning tuning;
  final CarState state;
  final LapTracker tracker;
  final BoostMeter meter;

  /// Where the car is relative to the road, updated every step.
  TrackProjection projection;

  /// Seconds of boost left; the car is boosting while this is above zero.
  double boostSeconds = 0;

  /// True once a mode rule has dropped the car (Elimination).
  bool eliminated = false;

  /// Step number of the last contact with another car, or null.
  int? lastContactTick;

  /// Steps spent driving cleanly, and steps spent racing, for the
  /// clean-driving score.
  int cleanTicks = 0;
  int racingTicks = 0;

  /// 1 for the leader.
  int position = 1;

  bool get boosting => boostSeconds > 0;
  bool get finished => tracker.finished;

  /// Total race distance covered, used to rank cars.
  double get progress => tracker.totalDistance;
}

/// The pure race state machine: grid, countdown, start, laps, finish and
/// positions. It reads the player's [DriveInput] each step and asks each
/// rival's [CarController] for theirs, then advances every car one fixed step.
///
/// Nothing here reads a clock or draws a random number, so the same config,
/// controllers and inputs always give the same race.
final class RaceSimulation {
  RaceSimulation({
    required this.config,
    List<Vehicle>? rivalVehicles,
    this.controllers = const <CarController>[],
    CarTuning playerTuning = const CarTuning(),
    CarTuning rivalTuning = const CarTuning(),
    this.wind = Vec2.zero,
    double startingBoost = 0,
    this.assist,
    bool boostPads = false,
    bool boostOrbs = false,
    this.powerUps = PowerUps.none,
  })  : geometry = TrackGeometry.of(config.track),
        assert(
          rivalVehicles == null || rivalVehicles.length == config.rivals.length,
          'one vehicle per rival',
        ) {
    final List<Vehicle> vehicles = rivalVehicles ??
        List<Vehicle>.filled(config.rivals.length, config.vehicle);
    orbs = boostOrbs ? BoostOrbs.forTrack(config.track, geometry) : const <BoostOrb>[];
    _orbLap = List<int>.filled(orbs.length, -1);
    _rivalOrbLap = List<List<int>>.generate(config.fieldSize, (_) => List<int>.filled(orbs.length, -1));
    pads = boostPads ? BoostPads.forTrack(config.track, geometry) : const <BoostPad>[];
    // Rivals get the same stabilising grip as the player so they stay on the
    // road at the speeds they plan for.
    // Power-ups are the player's alone; the rivals keep their normal boost.
    final CarTuning shownRivalTuning = assist == null ? rivalTuning : assist!.stabilise(rivalTuning);
    final CarTuning shownPlayerTuning =
        _withFill(assist == null ? playerTuning : assist!.stabilise(playerTuning), powerUps.fillMultiplier);
    final int field = config.fieldSize;
    cars = <RaceCar>[];
    for (int i = 0; i < field; i++) {
      final bool isPlayer = i == 0;
      // The player starts mid-grid with rivals ahead and behind. Slots are
      // staggered 3.5 m apart and alternate sides.
      final int playerSlot = (field - 1) ~/ 2;
      final int slot = isPlayer ? playerSlot : (i - 1 < playerSlot ? i - 1 : i);
      final double back = 8.0 + 3.5 * slot;
      final double side = (slot.isEven ? -1.0 : 1.0) * 0.4;
      final double startDistance = geometry.length - back;
      final Vec2 tangent = geometry.tangentAt(startDistance);
      final double halfWidth = geometry.widthAt(startDistance) / 2;
      final Vec2 position = geometry.positionAt(startDistance) +
          tangent.perpendicular * (side * halfWidth);
      final CarState state = CarState(position: position, heading: tangent.angle);
      cars.add(
        RaceCar._(
          index: i,
          id: isPlayer ? 'player' : config.rivals[i - 1].id,
          isPlayer: isPlayer,
          rival: isPlayer ? null : config.rivals[i - 1],
          vehicle: isPlayer ? config.vehicle : vehicles[i - 1],
          tuning: isPlayer ? shownPlayerTuning : shownRivalTuning,
          state: state,
          tracker: LapTracker(
            trackLength: geometry.length,
            checkpointFractions: config.track.checkpointFractions,
            laps: config.laps,
            startBehindLine: back,
          ),
          meter: BoostMeter(initial: isPlayer ? startingBoost + powerUps.startingBoost : 0),
          projection: geometry.project(position),
        ),
      );
    }
    _updateRanking();
  }

  static CarTuning _withFill(CarTuning t, double multiplier) => CarTuning(
        topSpeedMultiplier: t.topSpeedMultiplier,
        gripMultiplier: t.gripMultiplier,
        steadiness: t.steadiness,
        recovery: t.recovery,
        meterFillMultiplier: t.meterFillMultiplier * multiplier,
      );

  /// The fixed step: 60 per second.
  static const double dt = 1 / 60;
  static const int ticksPerSecond = 60;

  /// Steps of countdown before the start (three seconds).
  static const int countdownTicks = 180;

  /// How far outside the road edge a car can go before it is held back, in
  /// metres.
  static const double runoff = 14;

  /// Steps after a contact during which driving is not "clean".
  static const int contactMemoryTicks = 60;

  final RaceConfig config;
  final TrackGeometry geometry;

  /// One controller per rival, in the order of [RaceConfig.rivals]. A missing
  /// one leaves that rival standing still.
  final List<CarController> controllers;

  /// Constant sideways push on every car, in m/s squared (Galilee wind).
  final Vec2 wind;

  /// Makes the player's car easy to drive; null drives it exactly as asked.
  final PlayerAssist? assist;

  /// The boost pads on the road; empty when the race has none.
  late final List<BoostPad> pads;

  /// The boost orbs on the road; empty when the race has none.
  late final List<BoostOrb> orbs;

  /// For each orb, the lap the player last took it on (-1 for never).
  late final List<int> _orbLap;

  /// For each car and orb, the lap that car last took it on (rivals only).
  late final List<List<int>> _rivalOrbLap;

  /// What the player watched videos for before this race.
  final PowerUps powerUps;

  /// How many orbs the player has taken in this race.
  int orbsTaken = 0;

  /// Lines of three orbs the player took in full, and the count per line.
  int fullLines = 0;
  final Map<int, int> _lineTaken = <int, int>{};

  /// How many orbs were on the road over the whole race.
  int get orbsTotal => orbs.length * config.laps;

  /// Whether orb [index] can still be taken by the player on this lap.
  bool orbAvailable(int index) => _orbLap[index] != player.tracker.lap;

  late final List<RaceCar> cars;

  RacePhase _phase = RacePhase.countdown;
  int _countdownLeft = countdownTicks;
  int _raceTick = 0;
  int? _finishTick;

  RacePhase get phase => _phase;

  /// Steps since the lights went out.
  int get raceTick => _raceTick;

  /// Seconds since the lights went out.
  double get elapsedSeconds => _raceTick * dt;

  /// Seconds of countdown left (0 once racing).
  double get countdownSeconds => _countdownLeft * dt;

  RaceCar get player => cars.first;

  /// The longest a race can run before it ends with whoever has finished.
  int get maxTicks =>
      ((config.track.parLapSeconds * config.laps * 3 + 60) * ticksPerSecond).round();

  /// Advances the race by one step with the player's [playerInput].
  void step(DriveInput playerInput) {
    if (_phase == RacePhase.finished) return;
    if (_phase == RacePhase.countdown) {
      _countdownLeft--;
      if (_countdownLeft <= 0) _phase = RacePhase.racing;
      return;
    }

    final List<DriveInput> inputs = <DriveInput>[];
    for (final RaceCar car in cars) {
      if (car.finished || car.eliminated) {
        inputs.add(const DriveInput(brake: 0.3));
      } else if (car.isPlayer) {
        inputs.add(assist?.apply(this, car, playerInput) ?? playerInput);
      } else {
        final int c = car.index - 1;
        inputs.add(c < controllers.length ? controllers[c].drive(this, car) : DriveInput.idle);
      }
    }

    for (final RaceCar car in cars) {
      _stepCar(car, inputs[car.index]);
    }
    _resolveContacts();
    for (final RaceCar car in cars) {
      _afterMove(car, inputs[car.index]);
    }
    _raceTick++;
    _updateRanking();
    _checkFinish();
  }

  /// The instant gain, as a share of the vehicle's top speed, when a boost starts.
  static const double boostKick = 0.12;

  void _stepCar(RaceCar car, DriveInput input) {
    if (!car.boosting && input.boost && !car.finished && car.meter.spend()) {
      car.boostSeconds = car.vehicle.boost.durationSeconds;
      // The surge is felt at once: a kick of speed along the car's heading.
      car.state.velocity = car.state.velocity + car.state.forward * (car.vehicle.maxSpeed * boostKick);
    }
    final SurfaceType surfaceType = car.projection.onTrack
        ? geometry.surfaceAt(car.projection.distance / geometry.length)
        : SurfaceModel.offTrack;
    final SurfaceEffect surface = SurfaceModel.effect(
      surfaceType,
      car.vehicle.kind,
      steadiness: car.tuning.steadiness,
    );
    CarPhysics.step(
      car.state,
      car.vehicle,
      car.tuning,
      input,
      surface,
      dt: dt,
      boosting: car.boosting,
      wind: wind,
    );
    if (car.boostSeconds > 0) {
      car.boostSeconds = car.boostSeconds - dt;
      if (car.boostSeconds < 0) car.boostSeconds = 0;
    }
  }

  void _resolveContacts() {
    for (int i = 0; i < cars.length; i++) {
      for (int j = i + 1; j < cars.length; j++) {
        final RaceCar a = cars[i];
        final RaceCar b = cars[j];
        if (a.eliminated || b.eliminated) continue;
        if (CarPhysics.resolveContact(a.state, a.vehicle, b.state, b.vehicle)) {
          a.lastContactTick = _raceTick;
          b.lastContactTick = _raceTick;
        }
      }
    }
  }

  /// Seconds between free comeback segments.
  static const int comebackCooldownTicks = 900;

  /// Boost the player earns per second per place below fourth.
  static const double behindFillRate = 0.03;

  int _comebackReady = 0;
  int _lastPosition = 0;
  bool _wasPressing = false;

  /// Times the player pressed boost with nothing to spend, and the largest
  /// distance behind the leader in metres; shown in test builds.
  int emptyBoostTaps = 0;
  double maxBehind = 0;

  /// Help for a player who is behind: a free segment when a rival passes (at
  /// most every 15 seconds) and a faster fill while 4th or lower.
  void _helpPlayer(RaceCar car, DriveInput input) {
    final bool pressing = input.boost;
    if (pressing && !_wasPressing && !car.boosting && !car.meter.canSpend) emptyBoostTaps++;
    _wasPressing = pressing;
    if (_comebackReady > 0) _comebackReady--;
    if (_lastPosition != 0 && car.position > _lastPosition && _comebackReady == 0 && !car.meter.canSpend) {
      car.meter.grant(1);
      _comebackReady = comebackCooldownTicks;
      comebackCount++;
    }
    _lastPosition = car.position;
    if (car.position > 3) car.meter.grant(behindFillRate * (car.position - 3) * dt);
    double leader = 0;
    for (final RaceCar c in cars) {
      if (c.progress > leader) leader = c.progress;
    }
    final double gap = leader - car.progress;
    if (gap > maxBehind) maxBehind = gap;
  }

  /// Free comeback segments given to the player this race.
  int comebackCount = 0;

  void _afterMove(RaceCar car, DriveInput input) {
    if (car.isPlayer && !car.finished && !car.eliminated) _helpPlayer(car, input);
    car.projection = geometry.project(car.state.position, hint: car.projection.index);

    // Hold a car that has gone far off the road.
    final double limit = car.projection.halfWidth + runoff;
    if (car.projection.lateral.abs() > limit) {
      final Vec2 normal = car.projection.tangent.perpendicular;
      final double sign = car.projection.lateral > 0 ? 1.0 : -1.0;
      final double excess = car.projection.lateral.abs() - limit;
      car.state.position = car.state.position - normal * (sign * excess);
      final double outward = car.state.velocity.dot(normal) * sign;
      if (outward > 0) {
        car.state.velocity = car.state.velocity - normal * (sign * outward);
      }
      car.state.velocity = car.state.velocity * 0.9;
      car.projection = geometry.project(car.state.position, hint: car.projection.index);
    }

    car.tracker.update(car.projection.distance, (_raceTick + 1) * dt);
    if (orbs.isNotEmpty && car.isPlayer && !car.finished) {
      final int lap = car.tracker.lap;
      for (int i = 0; i < orbs.length; i++) {
        if (_orbLap[i] != lap &&
            BoostOrbs.hit(orbs[i], car.projection.distance, car.projection.lateral, geometry.length, across: BoostOrbs.playerAcrossReach)) {
          _orbLap[i] = lap;
          orbsTaken++;
          final int line = lap * 100000 + i ~/ 3;
          final int inLine = (_lineTaken[line] ?? 0) + 1;
          _lineTaken[line] = inLine;
          if (inLine == 3) fullLines++;
          car.meter.grant(BoostOrbs.value);
        }
      }
    }
    if (orbs.isNotEmpty && !car.isPlayer && !car.finished && !car.eliminated) {
      _rivalTakesOrbs(car);
    }
    if (pads.isNotEmpty && !car.finished && !car.eliminated) {
      for (final BoostPad pad in pads) {
        if (BoostPads.hit(pad, car.projection.distance, car.projection.lateral, geometry.length)) {
          if (car.boostSeconds < BoostPads.boostSeconds) car.boostSeconds = BoostPads.boostSeconds;
          break;
        }
      }
    }

    if (car.finished || car.eliminated) return;
    car.racingTicks++;
    final bool recentContact = car.lastContactTick != null &&
        _raceTick - car.lastContactTick! < contactMemoryTicks;
    final bool clean = car.projection.onTrack && !recentContact;
    if (clean) car.cleanTicks++;

    final double multiplier = car.tuning.meterFillMultiplier;
    if (clean && car.state.forwardSpeed > 8) {
      car.meter.addCleanDriving(dt, multiplier: multiplier);
    }
    if (car.state.drifting) car.meter.addDrift(dt, multiplier: multiplier);
    car.meter.updateSlipstream(_inSlipstream(car), dt, multiplier: multiplier);
  }

  bool _inSlipstream(RaceCar car) {
    final Vec2 forward = car.state.forward;
    final Vec2 right = forward.perpendicular;
    for (final RaceCar other in cars) {
      if (identical(other, car) || other.eliminated) continue;
      final Vec2 offset = other.state.position - car.state.position;
      final double ahead = offset.dot(forward);
      final double side = offset.dot(right);
      if (ahead > 3 && ahead < 22 && side.abs() < 2.5 && other.state.forwardSpeed > 10) {
        return true;
      }
    }
    return false;
  }

  void _updateRanking() {
    final List<RaceCar> order = List<RaceCar>.of(cars)..sort(_compare);
    for (int i = 0; i < order.length; i++) {
      order[i].position = i + 1;
    }
  }

  int _compare(RaceCar a, RaceCar b) {
    if (a.eliminated != b.eliminated) return a.eliminated ? 1 : -1;
    if (a.finished != b.finished) return a.finished ? -1 : 1;
    if (a.finished && b.finished) {
      final int byTime = a.tracker.finishSeconds!.compareTo(b.tracker.finishSeconds!);
      if (byTime != 0) return byTime;
    } else {
      final int byProgress = b.progress.compareTo(a.progress);
      if (byProgress != 0) return byProgress;
    }
    return a.index.compareTo(b.index);
  }

  void _checkFinish() {
    if (player.finished || _raceTick >= maxTicks) endRace();
  }

  /// Drops a car from the race (Elimination). If it is the player's car the
  /// race ends.
  void eliminate(RaceCar car) {
    car.eliminated = true;
    _updateRanking();
    if (car.isPlayer) endRace();
  }

  /// Ends the race now: used when a mode rule ends it (the player is dropped
  /// in Elimination, or caught in Escape Run).
  void endRace() {
    if (_phase == RacePhase.finished) return;
    _phase = RacePhase.finished;
    _finishTick = _raceTick;
  }

  /// Rivals do not steer to the drops, so as one passes a drop it takes it with
  /// a chance that rises with its skill. The roll comes from the race seed, the
  /// car, the drop and the lap, so a race replays the same.
  void _rivalTakesOrbs(RaceCar car) {
    final double skill = car.rival?.skill ?? 0.5;
    final double chance = 0.45 + 0.5 * skill;
    final int lap = car.tracker.lap;
    final List<int> taken = _rivalOrbLap[car.index];
    for (int i = 0; i < orbs.length; i++) {
      if (taken[i] == lap) continue;
      if (!BoostOrbs.hit(orbs[i], car.projection.distance, orbs[i].lateral, geometry.length)) continue;
      taken[i] = lap;
      int h = config.seed * 73856093 ^ car.index * 19349663 ^ i * 83492791 ^ lap * 2654435;
      h = (h ^ (h >> 13)) * 1274126177 & 0x7fffffff;
      if ((h % 1000) / 1000 < chance) car.meter.grant(BoostOrbs.value);
    }
  }

  /// Every car's result, ranked. Cars that had not finished when the race
  /// ended are ranked by distance covered and marked as not finished.
  List<RacerStanding> standings() {
    final List<RaceCar> order = List<RaceCar>.of(cars)..sort(_compare);
    final int endTick = _finishTick ?? _raceTick;
    return <RacerStanding>[
      for (final RaceCar car in order)
        RacerStanding(
          racerId: car.id,
          isPlayer: car.isPlayer,
          position: car.position,
          finished: car.finished,
          totalTime: _duration(car.tracker.finishSeconds ?? endTick * dt),
          lapTimes: <Duration>[for (final double s in car.tracker.lapTimes) _duration(s)],
        ),
    ];
  }

  /// The player's share of the race driven cleanly, 0 to 1.
  double get cleanDrivingScore =>
      player.racingTicks == 0 ? 0 : player.cleanTicks / player.racingTicks;

  /// The finished race as a [RaceResult]. Stars come from the star rules
  /// (batch p2c) and are passed in.
  RaceResult toResult({int stars = 0}) => RaceResult(
        trackId: config.track.id,
        mode: config.mode,
        seed: config.seed,
        standings: standings(),
        stars: stars,
        cleanDrivingScore: cleanDrivingScore,
        dropsTaken: orbsTaken,
        dropsTotal: orbsTotal,
        fullLines: fullLines,
        pointsMultiplier: powerUps.pointsMultiplier,
        emptyBoostTaps: emptyBoostTaps,
        maxBehindMetres: maxBehind,
        comebackCount: comebackCount,
      );

  /// A number that summarises the state of the race, for determinism tests:
  /// the same race always gives the same hash.
  int stateHash() {
    int hash = 0x811C9DC5;
    void mix(int value) {
      hash = ((hash ^ (value & 0xFFFFFFFF)) * 0x01000193) & 0xFFFFFFFF;
    }

    mix(_raceTick);
    for (final RaceCar car in cars) {
      mix((car.state.position.x * 1000).round());
      mix((car.state.position.y * 1000).round());
      mix((car.state.heading * 10000).round());
      mix((car.state.velocity.x * 1000).round());
      mix((car.state.velocity.y * 1000).round());
      mix(car.tracker.lap);
    }
    return hash;
  }

  static Duration _duration(double seconds) =>
      Duration(microseconds: (seconds * 1000000).round());
}
