import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_scene/scene.dart' as sc;
import 'package:ruach/core/logic/boost_orbs.dart';
import 'package:ruach/core/logic/boost_pads.dart';
import 'package:ruach/core/logic/ghost.dart';
import 'package:ruach/core/logic/mode_rules.dart';
import 'package:ruach/core/logic/race_rules.dart';
import 'package:ruach/core/logic/track_geometry.dart';
import 'package:ruach/core/models/track.dart';
import 'package:ruach/core/models/vec2.dart';
import 'package:ruach/core/models/vehicle.dart';
import 'package:ruach/game3d/chase_camera.dart';
import 'package:ruach/game3d/ribbon.dart';
import 'package:ruach/game3d/track_look.dart';
import 'package:ruach/game3d/vehicle_models.dart';
import 'package:ruach/providers/race_provider.dart';
import 'package:ruach/theme/tokens.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// The 3D race. It owns no rules: the race screen steps the simulation, and
/// this widget only reads it every frame and moves the 3D objects to match.
/// It rebuilds the whole world when the provider starts a new race.
final class RaceScene3D extends StatefulWidget {
  const RaceScene3D({required this.race, super.key, this.onReady});

  final RaceProvider race;

  /// Told false when a world starts loading and true when it can be seen (or
  /// when loading failed, so a race never waits for ever). The race screen
  /// holds the clock, the countdown and the music until it is true.
  final ValueChanged<bool>? onReady;

  @override
  State<RaceScene3D> createState() => _RaceScene3DState();
}

class _RaceScene3DState extends State<RaceScene3D> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  RaceSimulation? _building;
  _World? _world;

  @override
  void initState() {
    super.initState();
    widget.race.addListener(_check);
    _check();
  }

  @override
  void dispose() {
    widget.race.removeListener(_check);
    _spin.dispose();
    _world?.dispose();
    _world = null;
    super.dispose();
  }

  void _check() {
    final RaceSimulation? sim = widget.race.simulation;
    if (sim == null || identical(sim, _building)) return;
    _building = sim;
    _world?.dispose();
    _world = null;
    widget.onReady?.call(false);
    final Stopwatch loading = Stopwatch()..start();
    _World.build(sim, widget.race).then((_World world) {
      debugPrint('RUACH_LOAD ${loading.elapsedMilliseconds} ms');
      if (!mounted || !identical(_building, sim)) {
        world.dispose();
        return;
      }
      setState(() => _world = world);
      widget.onReady?.call(true);
    }, onError: (Object _) {
      if (mounted && identical(_building, sim)) widget.onReady?.call(true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final _World? world = _world;
    if (world == null) return _Loading(spin: _spin);
    return sc.SceneView(
      world.scene,
      cameraBuilder: (_) => world.camera,
      onTick: (Duration elapsed, double dt) => world.update(dt),
    );
  }
}

/// Shown while the track and vehicles load: a turning ring, so the screen is
/// never just dark.
final class _Loading extends StatelessWidget {
  const _Loading({required this.spin});

  final Animation<double> spin;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF14110D),
      child: Center(
        child: SizedBox(
          width: 64,
          height: 64,
          child: AnimatedBuilder(
            animation: spin,
            builder: (BuildContext _, Widget? child) =>
                CustomPaint(painter: _RingPainter(spin.value)),
          ),
        ),
      ),
    );
  }
}

final class _RingPainter extends CustomPainter {
  const _RingPainter(this.turn);

  final double turn;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect r = Offset.zero & size;
    final Paint faint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = const Color(0xFF3A3228);
    final Paint bright = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFF0A04B);
    canvas
      ..drawArc(r.deflate(4), 0, math.pi * 2, false, faint)
      ..drawArc(r.deflate(4), turn * math.pi * 2, math.pi * 0.6, false, bright);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.turn != turn;
}

/// Converts an sRGB channel (0 to 1) to the linear value the engine expects.
double _linear(double channel) => math.pow(channel, 2.2).toDouble();

sc.Material _flat(Color c) => sc.UnlitMaterial()..baseColorFactor = vm.Vector4(_linear(c.r), _linear(c.g), _linear(c.b), 1);

sc.Node _fromArrays(MeshArrays a, Color c) {
  final sc.MeshGeometry g = sc.MeshGeometry.fromArrays(
    positions: a.positions,
    normals: a.normals,
    indices: a.indices,
  );
  return sc.Node(mesh: sc.Mesh(g, _flat(c)));
}

/// One vehicle's root node and its flames, which sit hidden unless boosting.
final class _Vehicle {
  _Vehicle(this.root, this.flames);

  final sc.Node root;
  final sc.Node flames;
}

/// The 3D objects for one race.
final class _World {
  _World(this.sim, this.race);

  final RaceSimulation sim;
  final RaceProvider race;
  final sc.Scene scene = sc.Scene();
  final ChaseCamera rig = ChaseCamera();
  late final sc.PerspectiveCamera camera;
  final List<_Vehicle> _cars = <_Vehicle>[];
  final List<sc.Node> _orbs = <sc.Node>[];
  late final TrackLook look = TrackLook.of(sim.config.track);
  /// Parsed model files, kept for the whole app run and shared by every race,
  /// so a race does not decode the same files again (and again) in memory.
  static final Map<String, Future<sc.Node>> _templates = <String, Future<sc.Node>>{};

  static Future<sc.Node> _template(String path) => _templates[path] ??= sc.Node.fromGlbAsset(path);

  /// A model for one object: shares the cached file's meshes, except when
  /// [own] is true (the ghost fades its materials, so it needs its own copy).
  static Future<sc.Node> _model(String path, {bool own = false}) async {
    if (own) return sc.Node.fromGlbAsset(path);
    return _instance(await _template(path));
  }

  /// Lets go of everything in the scene when the race is over.
  void dispose() {
    scene.removeAll();
    _cars.clear();
    _orbs.clear();
    _ghost = null;
    _wall = null;
    _wallFront = null;
    _wallBack = null;
  }

  /// The Time Trial ghost: the player's best lap as a see-through car.
  _Vehicle? _ghost;

  /// The pursuit wall: two haze slabs behind the player, moved every frame.
  sc.Node? _wall;
  sc.Node? _wallFront;
  sc.Node? _wallBack;

  /// Orbs farther than this from the player (metres) are hidden.
  static const double orbRange = 160;
  static const double _hidden = -100;

  /// Horses decoded ahead of a race. Each horse needs its own copy (it is
  /// animated), and decoding one is the slowest part of opening a race.
  static final List<sc.Node> _horses = <sc.Node>[];
  static const int _horseStock = 12;

  static Future<void> _stockHorses() async {
    while (_horses.length < _horseStock) {
      _horses.add(await sc.Node.fromGlbAsset(VehicleModels.horse));
    }
  }

  static Future<sc.Node> _takeHorse() async =>
      _horses.isNotEmpty ? _horses.removeLast() : sc.Node.fromGlbAsset(VehicleModels.horse);

  static bool _warm = false;

  /// Loads what every race shares (the renderer and the scenery models) so a
  /// race does not have to wait for them. Safe to call more than once.
  static Future<void> warmUp() async {
    if (_warm) return;
    _warm = true;
    try {
      await sc.Scene.preload();
      await _stockHorses();
      for (final String path in PropModels.all()) {
        await _template(path);
      }
      for (final List<String> looks in VehicleModels.cars.values) {
        for (final String look in looks) {
          final String path = 'assets/models/cars/$look.glb';
          await _template(path);
        }
      }
    } on Object {
      _warm = false;
    }
  }

  static Future<_World> build(RaceSimulation sim, RaceProvider race) async {
    await sc.Scene.preload();
    final _World w = _World(sim, race);
    await w._populate();
    return w;
  }

  static Color _roadColour(SurfaceType s) => switch (s) {
        SurfaceType.asphalt => WorldColors.trackAsphalt,
        SurfaceType.dirt => WorldColors.trackDirt,
        SurfaceType.sand => WorldColors.trackSand,
        SurfaceType.cobble => WorldColors.trackCobble,
        SurfaceType.stone => WorldColors.trackStone,
        SurfaceType.ford => WorldColors.trackFord,
        SurfaceType.grass => WorldColors.trackGrass,
      };

  static Color _teamColour(String team) {
    int h = 17;
    for (final int u in team.codeUnits) {
      h = (h * 31 + u) & 0x7FFFFFFF;
    }
    return WorldColors.rivalCars[h % WorldColors.rivalCars.length];
  }

  Future<void> _populate() async {
    scene.skybox = sc.Skybox(
      sc.GradientSkySource(
        zenithColor: vm.Vector3(look.zenith.$1, look.zenith.$2, look.zenith.$3),
        horizonColor: vm.Vector3(look.horizon.$1, look.horizon.$2, look.horizon.$3),
        groundColor: vm.Vector3(0.3, 0.45, 0.25),
        sunColor: vm.Vector3(1, 0.95, 0.8),
      ),
    );
    final TrackGeometry g = sim.geometry;
    _addGround(g);
    for (final MapEntry<SurfaceType, MeshArrays> e in TrackMeshes.road(g).entries) {
      scene.add(_fromArrays(e.value, _roadColour(e.key)));
    }
    final (MeshArrays kerbA, MeshArrays kerbB) = TrackMeshes.kerbs(g);
    scene
      ..add(_fromArrays(kerbA, const Color(0xFFE23A2E)))
      ..add(_fromArrays(kerbB, WorldColors.line));
    _addStartLine(g);
    _addPads(g);
    final Color? barrier = look.barrier;
    if (barrier != null) scene.add(_fromArrays(TrackMeshes.barrier(g), barrier));
    final Stopwatch phase = Stopwatch()..start();
    await _addScenery(g);
    debugPrint('RUACH_LOAD scenery ${phase.elapsedMilliseconds} ms');
    _addOrbs();
    _addWall();
    final GhostLap? lap = race.ghost;
    if (lap != null) {
      final _Vehicle ghost = await _buildVehicle(sim.player, 0, ghost: true);
      _fade(ghost.root, 0.4);
      scene.add(ghost.root);
      _ghost = ghost;
    }
    phase.reset();
    debugPrint('RUACH_CARS ${sim.cars.map((RaceCar c) => c.isPlayer ? 'P' : c.vehicle.kind.name).join(',')}');
    for (int i = 0; i < sim.cars.length; i++) {
      final _Vehicle v = await _buildVehicle(sim.cars[i], i);
      scene.add(v.root);
      _cars.add(v);
    }
    debugPrint('RUACH_LOAD vehicles ${phase.elapsedMilliseconds} ms');
    unawaited(_stockHorses());
    camera = sc.PerspectiveCamera(
      position: vm.Vector3(0, 6, -10),
      target: vm.Vector3(0, 1, 0),
      fovRadiansY: 75 * math.pi / 180,
      fovNear: 0.3,
      fovFar: 700,
    );
    final RaceCar p = sim.player;
    rig.snapTo(position: p.state.position, heading: p.state.heading);
    _place();
  }

  void _addGround(TrackGeometry g) {
    double minX = double.infinity;
    double maxX = -double.infinity;
    double minZ = double.infinity;
    double maxZ = -double.infinity;
    for (double d = 0; d < g.length; d += 20) {
      final Vec2 p = g.positionAt(d);
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minZ = math.min(minZ, p.y);
      maxZ = math.max(maxZ, p.y);
    }
    final double size = math.max(maxX - minX, maxZ - minZ) + 700;
    final Color ground = look.ground;
    scene.add(
      sc.Node(mesh: sc.Mesh(sc.PlaneGeometry(width: size, depth: size), _flat(ground)))
        ..position = vm.Vector3((minX + maxX) / 2, -0.05, (minZ + maxZ) / 2),
    );
  }

  void _addStartLine(TrackGeometry g) {
    final Vec2 c = g.positionAt(0);
    final Vec2 t = g.tangentAt(0);
    scene.add(
      sc.Node(
        mesh: sc.Mesh(sc.CuboidGeometry(vm.Vector3(g.widthAt(0), 0.04, 1.4)), _flat(WorldColors.line)),
      )
        ..position = vm.Vector3(c.x, 0.1, c.y)
        ..rotation = _yaw(t.angle),
    );
  }

  void _addPads(TrackGeometry g) {
    for (final BoostPad pad in sim.pads) {
      final Vec2 side = g.tangentAt(pad.distance).perpendicular;
      final Vec2 p = g.positionAt(pad.distance) + side * pad.lateral;
      scene.add(
        sc.Node(mesh: sc.Mesh(sc.CuboidGeometry(vm.Vector3(3, 0.04, 5)), _flat(WorldColors.sceneryWater)))
          ..position = vm.Vector3(p.x, 0.1, p.y)
          ..rotation = _yaw(g.tangentAt(pad.distance).angle),
      );
    }
  }

  Future<void> _addScenery(TrackGeometry g) async {
    final int seed = sim.config.track.number * 131 + 7;
    for (final (double x, double z, double u) in TrackMeshes.scenery(g, seed, spacing: look.spacing * 0.6)) {
      final Prop kind = look.pick(u);
      final int variant = (u * 997).floor();
      final String path = PropModels.path(kind, variant);
      final sc.Node template = await _template(path);
      final double k = PropModels.scale[kind]! * (0.8 + 0.5 * ((u * 31) % 1));
      scene.add(
        sc.Node()
          ..add(_instance(template))
          ..scale = vm.Vector3.all(k)
          ..position = vm.Vector3(x, 0, z)
          ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), u * 6.28),
      );
    }
  }

  /// A new node tree that shares the template's meshes, so each tree is a few
  /// nodes and the model file is read once.
  static sc.Node _instance(sc.Node t) {
    final sc.Node n = sc.Node(name: t.name, localTransform: t.localTransform.clone(), mesh: t.mesh);
    for (final sc.Node c in t.children) {
      n.add(_instance(c));
    }
    return n;
  }

  void _addOrbs() {
    for (int i = 0; i < sim.orbs.length; i++) {
      final sc.Node n = sc.Node(
        mesh: sc.Mesh(sc.SphereGeometry(radius: 0.9), _flat(const Color(0xFFFFC400))),
      )..position = vm.Vector3(0, _hidden, 0);
      scene.add(n);
      _orbs.add(n);
    }
  }

  /// Rotation that turns the model's +Z nose to the simulation heading.
  static vm.Quaternion _yaw(double heading) =>
      vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), math.pi / 2 - heading);

  /// Builds one vehicle: the approved model, the horse for chariots, boost
  /// flames at the back, and a yellow disc under the player's own vehicle.
  Future<_Vehicle> _buildVehicle(RaceCar car, int index, {bool ghost = false}) async {
    final sc.Node root = sc.Node();
    final VehicleKind kind = car.vehicle.kind;
    final Color colour = car.isPlayer ? WorldColors.playerCar : _teamColour(car.rival?.team ?? car.id);
    double rear = -2.4;
    if (VehicleModels.isChariot(kind)) {
      root.add(await _model(VehicleModels.chariot(kind, colour), own: ghost));
      for (final HorseSlot slot in VehicleModels.horses(kind)) {
        final sc.Node model = await _takeHorse();
        root.add(
          sc.Node()
            ..add(model)
            ..scale = vm.Vector3.all(slot.scale)
            ..position = vm.Vector3(slot.x, 0, slot.z - 50 * slot.scale),
        );
        final sc.Animation? run = model.findAnimationByName('Armature|Run') ??
            (model.parsedAnimations.isNotEmpty ? model.parsedAnimations.first : null);
        if (run != null) {
          model.createAnimationClip(run)
            ..loop = true
            ..play();
        }
      }
    } else {
      final sc.Node body = await _model(VehicleModels.car(kind, car.isPlayer ? 0 : index + 1), own: ghost);
      root.add(sc.Node()
        ..add(body)
        ..scale = vm.Vector3.all(VehicleModels.carScale));
      rear = -2.7;
    }
    if (car.isPlayer && !ghost) {
      root.add(
        sc.Node(
          mesh: sc.Mesh(
            sc.CylinderGeometry(bottomRadius: 2.5, topRadius: 2.5, height: 0.02, radialSegments: 28),
            _flat(WorldColors.playerCar),
          ),
        )..position = vm.Vector3(0, 0.11, 0),
      );
    }
    final sc.Node flames = sc.Node();
    for (final double side in <double>[-0.55, 0.55]) {
      flames.add(
        sc.Node(
          mesh: sc.Mesh(
            sc.CylinderGeometry(bottomRadius: 0.32, topRadius: 0, height: 2.4, radialSegments: 10),
            _flat(const Color(0xFFFF8A00)),
          ),
        )
          ..position = vm.Vector3(side, 0.7, rear - 1.2)
          ..rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), -math.pi / 2),
      );
    }
    flames.position = vm.Vector3(0, _hidden, 0);
    root.add(flames);
    return _Vehicle(root, flames);
  }

  /// Makes every surface under [n] see-through.
  static void _fade(sc.Node n, double alpha) {
    final sc.Mesh? m = n.mesh;
    if (m != null) {
      for (final sc.MeshPrimitive p in m.primitives) {
        final sc.Material mat = p.material;
        if (mat is sc.PhysicallyBasedMaterial) {
          final vm.Vector4 c = mat.baseColorFactor;
          mat
            ..alphaMode = sc.AlphaMode.blend
            ..baseColorFactor = vm.Vector4(c.x, c.y, c.z, alpha);
        }
      }
    }
    for (final sc.Node child in n.children) {
      _fade(child, alpha);
    }
  }

  sc.Node _slab(Color c, double alpha, double height) {
    final sc.UnlitMaterial mat = sc.UnlitMaterial()
      ..alphaMode = sc.AlphaMode.blend
      ..baseColorFactor = vm.Vector4(_linear(c.r), _linear(c.g), _linear(c.b), alpha);
    return sc.Node(mesh: sc.Mesh(sc.CuboidGeometry(vm.Vector3(180, height, 30)), mat));
  }

  /// The pursuit wall: in an Escape Run it is the real danger and sits where
  /// the simulation says; on other pursuit tracks it is a fainter haze.
  void _addWall() {
    final bool escape = race.escape != null;
    if (!escape && !sim.config.track.pursuit) return;
    final double a = escape ? 0.6 : 0.3;
    final sc.Node front = _slab(WorldColors.trackSand, a, 16);
    final sc.Node back = _slab(WorldColors.trackDirt, a, 12);
    final sc.Node root = sc.Node()
      ..add(front)
      ..add(back);
    scene.add(root);
    _wall = root;
    _wallFront = front;
    _wallBack = back;
  }

  void _placeWall() {
    final sc.Node? wall = _wall;
    if (wall == null) return;
    final EscapeRun? escape = race.escape;
    final double gap = escape == null ? 90 : escape.gap.clamp(0, 400).toDouble();
    final RaceCar p = sim.player;
    wall
      ..position = vm.Vector3(p.state.position.x, 0, p.state.position.y)
      ..rotation = _yaw(p.projection.tangent.angle);
    _wallFront!.position = vm.Vector3(0, 8, -(gap + 15));
    _wallBack!.position = vm.Vector3(0, 6, -(gap + 45));
  }

  void _placeGhost() {
    final _Vehicle? ghost = _ghost;
    final GhostLap? lap = race.ghost;
    if (ghost == null) return;
    if (lap == null || sim.phase == RacePhase.countdown) {
      ghost.root.position = vm.Vector3(0, _hidden, 0);
      return;
    }
    final double t = sim.elapsedSeconds;
    final Vec2 pos = lap.positionAt(t);
    ghost.root
      ..position = vm.Vector3(pos.x, 0, pos.y)
      ..rotation = _yaw(lap.headingAt(t));
  }

  double _time = 0;

  void update(double dt) {
    _time += dt;
    final RaceCar p = sim.player;
    rig.update(
      dt,
      position: p.state.position,
      heading: p.state.heading,
      speed: p.state.speed,
      boosting: p.boosting,
    );
    _place();
  }

  void _place() {
    _placeWall();
    _placeGhost();
    for (int i = 0; i < _cars.length && i < sim.cars.length; i++) {
      final RaceCar c = sim.cars[i];
      _cars[i].root
        ..position = vm.Vector3(c.state.position.x, 0, c.state.position.y)
        ..rotation = _yaw(c.state.heading);
      _cars[i].flames.position = c.boosting
          ? vm.Vector3(0, 0, 0)
          : vm.Vector3(0, _hidden, 0);
      if (c.boosting) {
        final double pulse = 0.8 + 0.3 * math.sin(_time * 40 + i);
        _cars[i].flames.scale = vm.Vector3(1, 1, pulse);
      }
    }
    final TrackGeometry g = sim.geometry;
    final double here = sim.player.projection.distance;
    for (int i = 0; i < _orbs.length; i++) {
      final BoostOrb orb = sim.orbs[i];
      double ahead = (orb.distance - here) % g.length;
      if (ahead > g.length / 2) ahead -= g.length;
      if (ahead.abs() > orbRange || !sim.orbAvailable(i)) {
        _orbs[i].position = vm.Vector3(0, _hidden, 0);
        continue;
      }
      final Vec2 side = g.tangentAt(orb.distance).perpendicular;
      final Vec2 pos = g.positionAt(orb.distance) + side * orb.lateral;
      _orbs[i].position = vm.Vector3(pos.x, 1.3 + 0.2 * math.sin(_time * 5 + i), pos.y);
    }
    final ScenePoint e = rig.eye;
    final ScenePoint t = rig.target;
    camera
      ..position = vm.Vector3(e.$1, e.$2, e.$3)
      ..target = vm.Vector3(t.$1, t.$2, t.$3);
  }
}

/// Starts loading the shared 3D models in the background, once the app is up.
Future<void> warmUpRaceScene() => _World.warmUp();
