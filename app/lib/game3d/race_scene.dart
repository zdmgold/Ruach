import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_scene/scene.dart' as sc;
import 'package:ruach/core/logic/boost_orbs.dart';
import 'package:ruach/core/logic/boost_pads.dart';
import 'package:ruach/core/logic/race_rules.dart';
import 'package:ruach/core/logic/track_geometry.dart';
import 'package:ruach/core/models/track.dart';
import 'package:ruach/core/models/vec2.dart';
import 'package:ruach/core/models/vehicle.dart';
import 'package:ruach/game3d/chase_camera.dart';
import 'package:ruach/game3d/ribbon.dart';
import 'package:ruach/providers/race_provider.dart';
import 'package:ruach/theme/tokens.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// The 3D race. It owns no rules: the race screen steps the simulation, and
/// this widget only reads it every frame and moves the 3D objects to match.
/// It rebuilds the whole world when the provider starts a new race.
final class RaceScene3D extends StatefulWidget {
  const RaceScene3D({required this.race, super.key});

  final RaceProvider race;

  @override
  State<RaceScene3D> createState() => _RaceScene3DState();
}

class _RaceScene3DState extends State<RaceScene3D> {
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
    super.dispose();
  }

  void _check() {
    final RaceSimulation? sim = widget.race.simulation;
    if (sim == null || identical(sim, _building)) return;
    _building = sim;
    _World.build(sim).then((_World world) {
      if (!mounted || !identical(_building, sim)) return;
      setState(() => _world = world);
    });
  }

  @override
  Widget build(BuildContext context) {
    final _World? world = _world;
    if (world == null) return const SizedBox.expand();
    return sc.SceneView(
      world.scene,
      cameraBuilder: (_) => world.camera,
      onTick: (Duration elapsed, double dt) => world.update(dt),
    );
  }
}

/// Converts an sRGB channel (0 to 1) to the linear value the engine expects.
double _linear(double channel) => math.pow(channel, 2.2).toDouble();

sc.Material _flat(Color c) => sc.UnlitMaterial()..baseColorFactor = vm.Vector4(_linear(c.r), _linear(c.g), _linear(c.b), 1);

sc.Node _box(vm.Vector3 size, Color c, vm.Vector3 at) =>
    sc.Node(mesh: sc.Mesh(sc.CuboidGeometry(size), _flat(c)))..position = at;

sc.Node _fromArrays(MeshArrays a, Color c) {
  final sc.MeshGeometry g = sc.MeshGeometry.fromArrays(
    positions: a.positions,
    normals: a.normals,
    indices: a.indices,
  );
  return sc.Node(mesh: sc.Mesh(g, _flat(c)));
}

/// The 3D objects for one race.
final class _World {
  _World(this.sim);

  final RaceSimulation sim;
  final sc.Scene scene = sc.Scene();
  final ChaseCamera rig = ChaseCamera();
  late final sc.PerspectiveCamera camera;
  final List<sc.Node> _cars = <sc.Node>[];
  final List<sc.Node> _orbs = <sc.Node>[];

  static const String horseAsset = 'assets/models/horse.glb';

  /// Orbs farther than this from the player (metres) are hidden.
  static const double orbRange = 160;
  static const double _hidden = -100;

  static Future<_World> build(RaceSimulation sim) async {
    await sc.Scene.preload();
    final _World w = _World(sim);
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
        zenithColor: vm.Vector3(0.25, 0.5, 0.9),
        horizonColor: vm.Vector3(0.8, 0.88, 0.95),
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
    _addScenery(g);
    _addOrbs();
    for (final RaceCar car in sim.cars) {
      final sc.Node node = await _buildVehicle(
        car.vehicle.kind,
        car.isPlayer ? WorldColors.playerCar : _teamColour(car.rival?.team ?? car.id),
      );
      scene.add(node);
      _cars.add(node);
    }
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
    final Color ground =
        sim.config.track.baseSurface == SurfaceType.sand ? WorldColors.groundSand : WorldColors.groundGrass;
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

  void _addScenery(TrackGeometry g) {
    final int seed = sim.config.track.number * 131 + 7;
    for (final (double x, double z, double s) in TrackMeshes.scenery(g, seed)) {
      final double h = 3 + 3 * s;
      scene
        ..add(_box(vm.Vector3(0.7, h, 0.7), const Color(0xFF7A5230), vm.Vector3(x, h / 2, z)))
        ..add(
          sc.Node(
            mesh: sc.Mesh(sc.SphereGeometry(radius: 1.9 + 1.2 * s), _flat(WorldColors.sceneryTree)),
          )..position = vm.Vector3(x, h + 1, z),
        );
    }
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

  Future<sc.Node> _buildVehicle(VehicleKind kind, Color body) async {
    final sc.Node root = sc.Node();
    final bool chariot = kind == VehicleKind.lightChariot || kind == VehicleKind.heavyChariot;
    if (chariot) {
      final double wide = kind == VehicleKind.heavyChariot ? 1.2 : 1.0;
      final sc.Node model = await sc.Node.fromGlbAsset(horseAsset);
      // Measured offline: about 920 units long, feet on y = 0, nose to +Z.
      const double k = 0.0027;
      root.add(
        sc.Node()
          ..add(model)
          ..scale = vm.Vector3.all(k)
          ..position = vm.Vector3(0, 0, 1.2 - 50 * k),
      );
      final sc.Animation? run = model.findAnimationByName('Armature|Run') ??
          (model.parsedAnimations.isNotEmpty ? model.parsedAnimations.first : null);
      if (run != null) {
        model.createAnimationClip(run)
          ..loop = true
          ..play();
      }
      root
        ..add(_box(vm.Vector3(1.7 * wide, 0.25, 1.9), body, vm.Vector3(0, 0.6, -1.3)))
        ..add(_box(vm.Vector3(1.7 * wide, 0.9, 0.2), body, vm.Vector3(0, 1.05, -2.15)))
        ..add(_box(vm.Vector3(0.12, 0.12, 1.6), const Color(0xFF6B4423), vm.Vector3(0, 0.62, 0.0)));
      _wheels(root, 0.55, 0.95 * wide, <double>[-1.3]);
    } else {
      final bool big = kind == VehicleKind.utility4x4;
      final double h = big ? 0.9 : 0.7;
      root
        ..add(_box(vm.Vector3(2.2, h, 4.6), body, vm.Vector3(0, 0.55 + h / 2, 0)))
        ..add(_box(vm.Vector3(1.8, 0.7, 2.0), const Color(0xFFCFE8F5), vm.Vector3(0, 0.55 + h + 0.35, -0.3)));
      _wheels(root, 0.5, 1.1, <double>[-1.5, 1.5]);
    }
    return root;
  }

  void _wheels(sc.Node root, double radius, double x, List<double> zs) {
    final sc.Material m = _flat(const Color(0xFF26211A));
    for (final double z in zs) {
      for (final double side in <double>[-1, 1]) {
        root.add(
          sc.Node(
            mesh: sc.Mesh(
              sc.CylinderGeometry(bottomRadius: radius, topRadius: radius, height: 0.35, radialSegments: 16),
              m,
            ),
          )
            ..position = vm.Vector3(side * x, radius, z)
            ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), math.pi / 2),
        );
      }
    }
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
    for (int i = 0; i < _cars.length && i < sim.cars.length; i++) {
      final RaceCar c = sim.cars[i];
      _cars[i]
        ..position = vm.Vector3(c.state.position.x, 0, c.state.position.y)
        ..rotation = _yaw(c.state.heading);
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
