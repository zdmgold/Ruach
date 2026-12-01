import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:ruach/core/logic/race_rules.dart';
import 'package:ruach/core/models/drive_input.dart';
import 'package:ruach/game/camera_rig.dart';
import 'package:ruach/game/effects.dart';
import 'package:ruach/game/ghost_component.dart';
import 'package:ruach/game/orbs_layer.dart';
import 'package:ruach/game/track_renderer.dart';
import 'package:ruach/game/vehicle_component.dart';
import 'package:ruach/providers/race_provider.dart';
import 'package:ruach/theme/tokens.dart';

/// The Flame game that hosts the race. It owns no rules: every frame it asks
/// the input for a [DriveInput], hands the frame time to the race provider
/// (which steps the simulation at a fixed 60 Hz) and draws what the
/// simulation holds. Menus, HUD and verse cards are ordinary Flutter widgets
/// around it.
final class RaceGame extends FlameGame {
  RaceGame({
    required this.race,
    required this.readInput,
    this.reduceMotion = false,
    this.drivesRace = true,
  });

  final RaceProvider race;

  /// The current input for this frame; the argument is the frame time in
  /// seconds.
  final DriveInput Function(double dt) readInput;

  /// True when the player asked for Reduce Motion: effects that shake or
  /// flash stay off.
  final bool reduceMotion;

  /// Whether this game steps the race itself. Flame runs `update` inside the
  /// widget's layout, where the HUD must not be told to rebuild, so the race
  /// screen turns this off and steps the race from a ticker instead.
  final bool drivesRace;

  late final RaceView view;

  @override
  Color backgroundColor() => WorldColors.groundGrass;

  @override
  Future<void> onLoad() async {
    view = RaceView(this);
    await add(view);
  }

  @override
  void update(double dt) {
    if (drivesRace && race.isRunning) race.advance(dt, readInput(dt));
    super.update(dt);
  }
}

/// The drawn race: track, cars and the camera that follows the player. It
/// rebuilds itself whenever the provider starts a new race.
final class RaceView extends Component {
  RaceView(this.game);

  final RaceGame game;
  final CameraRig rig = CameraRig();

  RaceSimulation? _sim;
  TrackRenderer? _renderer;
  double _time = 0;
  final Paint _streakPaint = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 4;

  /// The renderer for the current race, or null before one starts.
  TrackRenderer? get renderer => _renderer;

  /// How many cars are drawn.
  int get vehicleCount => children.whereType<VehicleComponent>().length;

  @override
  void update(double dt) {
    super.update(dt);
    final RaceSimulation? sim = game.race.simulation;
    if (sim == null) return;
    if (!identical(sim, _sim)) _rebuild(sim);
    final RaceCar player = sim.player;
    rig.update(
      dt,
      position: player.state.position,
      heading: player.state.heading,
      speed: player.state.speed,
      viewportWidth: game.canvasSize.x,
      boosting: player.boosting,
    );
    _time += dt;
  }

  void _rebuild(RaceSimulation sim) {
    _sim = sim;
    _renderer?.dispose();
    _renderer = TrackRenderer(sim.config.track);
    removeAll(children.toList());
    // Back to front: wall, effects, ghost, rivals, then the player on top.
    add(PursuitWall(race: game.race, reduceMotion: game.reduceMotion));
    add(EffectsLayer(race: game.race, reduceMotion: game.reduceMotion));
    add(OrbsLayer(race: game.race));
    add(GhostComponent(race: game.race));
    for (final RaceCar car in sim.cars.reversed) {
      add(
        VehicleComponent(
          car: car,
          color: car.isPlayer ? WorldColors.playerCar : VehicleArt.teamColor(car.rival?.team ?? car.id),
        ),
      );
    }
    rig.snapTo(
      position: sim.player.state.position,
      heading: sim.player.state.heading,
      viewportWidth: game.canvasSize.x,
    );
  }

  @override
  void renderTree(Canvas canvas) {
    final TrackRenderer? track = _renderer;
    if (track == null) return;
    final Vector2 size = game.canvasSize;
    canvas.save();
    canvas.clipRect(Offset.zero & Size(size.x, size.y));
    canvas.translate(size.x / 2, size.y * rig.anchorY);
    canvas.scale(rig.zoom);
    canvas.rotate(rig.rotation);
    canvas.translate(-rig.center.x, -rig.center.y);
    track.paint(canvas);
    super.renderTree(canvas);
    canvas.restore();
    _paintStreaks(canvas, size);
  }

  /// White streaks rushing past the edges of the screen while boosting.
  void _paintStreaks(Canvas canvas, Vector2 size) {
    final double amount = rig.boostAmount;
    if (amount < 0.05 || game.reduceMotion) return;
    const int count = 14;
    for (int i = 0; i < count; i++) {
      final double side = i.isEven ? 1 : -1;
      final double lane = 0.06 + 0.2 * ((i * 37 % 11) / 11);
      final double x = size.x * (side > 0 ? 1 - lane : lane);
      final double phase = ((_time * 1.8 + i * 0.173) % 1);
      final double y = size.y * phase;
      final double length = size.y * 0.16 * amount;
      _streakPaint.color = Color.fromRGBO(255, 255, 255, 0.55 * amount);
      canvas.drawLine(Offset(x, y), Offset(x, y + length), _streakPaint);
    }
  }

  @override
  void onRemove() {
    _renderer?.dispose();
    _renderer = null;
    super.onRemove();
  }
}
