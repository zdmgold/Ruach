import 'dart:math' as math;

import 'package:flutter/material.dart' hide Material;
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'world.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await Scene.preload();
  final world = await RaceWorld.load();
  runApp(ProtoApp(world));
}

class ProtoApp extends StatelessWidget {
  const ProtoApp(this.world, {super.key});

  final RaceWorld world;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(body: RaceView(world)),
    );
  }
}

class RaceView extends StatefulWidget {
  const RaceView(this.world, {super.key});

  final RaceWorld world;

  @override
  State<RaceView> createState() => _RaceViewState();
}

class _RaceViewState extends State<RaceView> {
  String _hud = '';
  double _fpsAcc = 0;
  int _fpsFrames = 0;
  double _fps = 0;

  void _tick(Duration elapsed, double dt) {
    final w = widget.world;
    w.step(dt.clamp(0.0, 0.05));
    _fpsAcc += dt;
    _fpsFrames++;
    if (_fpsAcc >= 0.5) {
      _fps = _fpsFrames / _fpsAcc;
      _fpsAcc = 0;
      _fpsFrames = 0;
      setState(() {
        _hud =
            'Place ${w.playerPlace} of ${w.racerCount}   '
            'Lap ${math.min(w.playerLap + 1, RaceWorld.laps)}/${RaceWorld.laps}   '
            '${_fps.toStringAsFixed(0)} fps';
      });
    }
  }

  void _touch(Offset p, Size size) {
    // Whole-screen steering: the finger's horizontal position is the lane.
    widget.world.steerTarget = ((p.dx / size.width) * 2 - 1).clamp(-1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.world;
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _touch(e.localPosition, size),
          onPointerMove: (e) => _touch(e.localPosition, size),
          child: Stack(
            children: [
              SceneView(
                w.scene,
                cameraBuilder: (_) => w.camera,
                onTick: _tick,
              ),
              Positioned(
                top: 12,
                left: 16,
                child: Text(
                  _hud,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    shadows: [Shadow(blurRadius: 4)],
                  ),
                ),
              ),
              const Positioned(
                bottom: 10,
                left: 0,
                right: 0,
                child: Center(
                  child: Text(
                    'Drag left and right to steer',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 16,
                      shadows: [Shadow(blurRadius: 4)],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
