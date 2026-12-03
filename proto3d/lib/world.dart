import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// The track: a closed oval in the XZ plane (Y is up).
class Track {
  Track({this.a = 70, this.b = 42, this.width = 12, int samples = 400}) {
    final pts = <vm.Vector3>[];
    for (var i = 0; i < samples; i++) {
      final t = i / samples * 2 * math.pi;
      pts.add(vm.Vector3(a * math.cos(t), 0, b * math.sin(t)));
    }
    _pts = pts;
    _cum = List<double>.filled(samples + 1, 0);
    for (var i = 0; i < samples; i++) {
      _cum[i + 1] = _cum[i] + (pts[(i + 1) % samples] - pts[i]).length;
    }
    length = _cum[samples];
  }

  final double a;
  final double b;
  final double width;
  late final List<vm.Vector3> _pts;
  late final List<double> _cum;
  late final double length;

  int get samples => _pts.length;

  /// Point and forward direction at distance [s] along the centreline.
  (vm.Vector3, vm.Vector3) at(double s) {
    s = s % length;
    var lo = 0;
    var hi = samples;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (_cum[mid] <= s) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final p0 = _pts[lo];
    final p1 = _pts[(lo + 1) % samples];
    final f = (s - _cum[lo]) / (_cum[lo + 1] - _cum[lo]);
    final pos = p0 + (p1 - p0) * f;
    final dir = (p1 - p0)..normalize();
    return (pos, dir);
  }

  vm.Vector3 pointAt(int i) => _pts[i % samples];
}

class Racer {
  Racer(this.node, this.baseSpeed, this.lane);

  final Node node;
  final double baseSpeed;
  double lane;
  double dist = 0;
  double speed = 0;
  Node? horse;
}

UnlitMaterial _flat(double r, double g, double b) =>
    UnlitMaterial()..baseColorFactor = vm.Vector4(r, g, b, 1);

Node _box(vm.Vector3 size, Material m, vm.Vector3 at) =>
    Node(mesh: Mesh(CuboidGeometry(size), m))..position = at;

class RaceWorld {
  RaceWorld._(this.track);

  static const laps = 3;
  static const still = bool.fromEnvironment('PROTO_STILL');

  final Track track;
  final Scene scene = Scene()
    ..skybox = Skybox(
      GradientSkySource(
        zenithColor: vm.Vector3(0.25, 0.5, 0.9),
        horizonColor: vm.Vector3(0.8, 0.88, 0.95),
        groundColor: vm.Vector3(0.3, 0.45, 0.25),
        sunColor: vm.Vector3(1, 0.95, 0.8),
      ),
    );
  late final PerspectiveCamera camera;
  late final Racer player;
  final List<Racer> racers = [];
  double steerTarget = 0;

  int get racerCount => racers.length;
  int get playerLap => (player.dist / track.length).floor();
  int get playerPlace =>
      1 + racers.where((r) => r != player && r.dist > player.dist).length;

  static Future<RaceWorld> load() async {
    final world = RaceWorld._(Track());
    await world._build();
    return world;
  }

  Future<Node> _chariot(Material body, Node? horseProto) async {
    final root = Node();
    // Cab, floor and two wheels, behind the horse.
    root.add(_box(vm.Vector3(1.6, 0.25, 1.8), body, vm.Vector3(0, 0.55, -2.4)));
    root.add(_box(vm.Vector3(1.6, 0.9, 0.2), body, vm.Vector3(0, 1.0, -3.2)));
    root.add(_box(vm.Vector3(0.12, 0.12, 2.2), _flat(.4, .27, .12),
        vm.Vector3(0, 0.6, -0.9)));
    final wheelM = _flat(.25, .17, .08);
    for (final x in [-1.0, 1.0]) {
      root.add(
        Node(
            mesh: Mesh(
              CylinderGeometry(
                bottomRadius: 0.55,
                topRadius: 0.55,
                height: 0.18,
                radialSegments: 16,
              ),
              wheelM,
            ),
          )
          ..position = vm.Vector3(x, 0.55, -2.4)
          ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), math.pi / 2),
      );
    }
    return root;
  }

  Future<void> _build() async {
    // Ground and road.
    scene.add(
      Node(
        mesh: Mesh(
          PlaneGeometry(width: 600, depth: 600),
          _flat(.28, .5, .22),
        ),
      )..position = vm.Vector3(0, -0.05, 0),
    );
    final road = _flat(.32, .31, .3);
    final red = _flat(.8, .15, .12);
    final white = _flat(.92, .92, .9);
    final n = track.samples ~/ 4;
    for (var i = 0; i < n; i++) {
      final p0 = track.pointAt(i * 4);
      final p1 = track.pointAt(i * 4 + 4);
      final d = p1 - p0;
      final len = d.length + 0.6;
      final yaw = math.atan2(d.x, d.z);
      final q = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), yaw);
      final mid = (p0 + p1) * 0.5;
      final side = vm.Vector3(d.z, 0, -d.x)..normalize();
      scene.add(
        Node(
            mesh: Mesh(
              CuboidGeometry(vm.Vector3(track.width, 0.1, len)),
              road,
            ),
          )
          ..position = mid
          ..rotation = q,
      );
      for (final sgn in [-1.0, 1.0]) {
        scene.add(
          Node(
              mesh: Mesh(
                CuboidGeometry(vm.Vector3(0.7, 0.18, len)),
                (i.isEven ? red : white),
              ),
            )
            ..position = mid + side * (sgn * (track.width / 2 + 0.35))
            ..rotation = q,
        );
      }
    }
    // Start line.
    final (sp, sd) = track.at(0);
    scene.add(
      Node(
          mesh: Mesh(
            CuboidGeometry(vm.Vector3(track.width, 0.12, 1.2)),
            white,
          ),
        )
        ..position = sp + vm.Vector3(0, 0.02, 0)
        ..rotation = vm.Quaternion.axisAngle(
          vm.Vector3(0, 1, 0),
          math.atan2(sd.x, sd.z),
        ),
    );
    // Trees, outside and inside the oval.
    final trunk = _flat(.4, .27, .15);
    final leaf = _flat(.12, .38, .14);
    final rnd = math.Random(7);
    for (var i = 0; i < 90; i++) {
      final t = rnd.nextDouble() * 2 * math.pi;
      final out = rnd.nextBool();
      final k = out ? 1.25 + rnd.nextDouble() * 0.6 : 0.3 + rnd.nextDouble() * 0.4;
      final x = track.a * k * math.cos(t);
      final z = track.b * k * math.sin(t);
      final h = 3 + rnd.nextDouble() * 3;
      scene.add(_box(vm.Vector3(0.6, h, 0.6), trunk, vm.Vector3(x, h / 2, z)));
      scene.add(
        Node(
          mesh: Mesh(SphereGeometry(radius: 1.8 + rnd.nextDouble()), leaf),
        )..position = vm.Vector3(x, h + 1, z),
      );
    }

    // Horse template.
    final bodyColours = [
      _flat(.2, .45, .9),
      _flat(.9, .75, .1),
      _flat(.85, .25, .25),
      _flat(.6, .3, .8),
    ];
    final lanes = [-3.5, -1.2, 1.2, 3.5];
    for (var i = 0; i < 4; i++) {
      final root = Node();
      final model = await Node.fromGlbAsset('assets/horse.glb');
      final horse = Node()..add(model);
      root.add(horse);
      final bb = model.combinedWorldBounds;
      if (bb != null) {
        final size = bb.max - bb.min;
        debugPrint('HORSE bounds min=${bb.min} max=${bb.max} size=$size');
        final longest = math.max(size.x, math.max(size.y, size.z));
        final k = longest > 0 ? 3.0 / longest : 1.0;
        horse
          ..scale = vm.Vector3.all(k)
          ..position = vm.Vector3(
            -(bb.min.x + bb.max.x) / 2 * k,
            -bb.min.y * k,
            1.8 - (bb.min.z + bb.max.z) / 2 * k,
          );
      }
      final anim = model.findAnimationByName('Run') ??
          (model.parsedAnimations.isNotEmpty ? model.parsedAnimations.first : null);
      if (anim != null) {
        model.createAnimationClip(anim)
          ..loop = true
          ..play();
      }
      root.add(await _chariot(bodyColours[i], null));
      scene.add(root);
      final r = Racer(root, i == 0 ? 0 : 20.5 + i * 0.4, lanes[i]);
      r.dist = -i * 3.0;
      racers.add(r);
    }
    player = racers.first;

    camera = PerspectiveCamera(
      position: vm.Vector3(0, 6, -10),
      target: vm.Vector3(0, 1, 0),
      fovNear: 0.3,
      fovFar: 600,
    );
    _placeCamera(1);
  }

  static const _playerSpeed = 23.0;

  void step(double dt) {
    final laneMax = track.width / 2 - 1.8;
    if (still) dt = 0;
    for (final r in racers) {
      if (identical(r, player)) {
        final targetLane = steerTarget * laneMax;
        r.lane += (targetLane - r.lane) * math.min(1.0, dt * 4);
        r.speed = _playerSpeed;
      } else {
        r.speed += (r.baseSpeed - r.speed) * math.min(1.0, dt * 2);
      }
      r.dist += r.speed * dt;
      final (p, d) = track.at(r.dist);
      final side = vm.Vector3(d.z, 0, -d.x);
      final pos = p + side * r.lane;
      r.node
        ..position = pos
        ..rotation = vm.Quaternion.axisAngle(
          vm.Vector3(0, 1, 0),
          math.atan2(d.x, d.z),
        );
    }
    _placeCamera(still ? 1.0 : math.min(1.0, dt * 5));
  }

  void _placeCamera(double k) {
    final (p, d) = track.at(player.dist);
    final side = vm.Vector3(d.z, 0, -d.x);
    final base = p + side * player.lane;
    final eye = base - d * 11 + vm.Vector3(0, 5.2, 0);
    final look = base + d * 14 + vm.Vector3(0, 0.5, 0);
    camera.position += (eye - camera.position) * k;
    camera.target += (look - camera.target) * k;
  }
}
