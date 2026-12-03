import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/models/vec2.dart';
import 'package:ruach/game3d/chase_camera.dart';

void main() {
  test('after a snap the eye sits behind and above the player, looking ahead', () {
    final ChaseCamera cam = ChaseCamera();
    cam.snapTo(position: const Vec2(10, 20), heading: 0);
    final ScenePoint e = cam.eye;
    final ScenePoint t = cam.target;
    expect(e.$1, lessThan(10));
    expect(e.$3, closeTo(20, 1e-9));
    expect(e.$2, greaterThan(2));
    expect(t.$1, greaterThan(e.$1 + 5));
  });

  test('the camera follows the heading round a corner', () {
    final ChaseCamera cam = ChaseCamera();
    cam.snapTo(position: Vec2.zero, heading: 0);
    for (int i = 0; i < 120; i++) {
      cam.update(1 / 60, position: Vec2.zero, heading: math.pi / 2, speed: 20);
    }
    final ScenePoint e = cam.eye;
    // Heading pi/2 points along +y, which is scene +z, so the eye is at -z.
    expect(e.$3, lessThan(-5));
    expect(e.$1.abs(), lessThan(1));
  });

  test('boosting and speed pull the camera back', () {
    final ChaseCamera slow = ChaseCamera()..snapTo(position: Vec2.zero, heading: 0);
    final ChaseCamera fast = ChaseCamera()..snapTo(position: Vec2.zero, heading: 0);
    for (int i = 0; i < 120; i++) {
      slow.update(1 / 60, position: Vec2.zero, heading: 0, speed: 0);
      fast.update(1 / 60, position: Vec2.zero, heading: 0, speed: 60, boosting: true);
    }
    expect(fast.eye.$1, lessThan(slow.eye.$1));
    expect(fast.boostAmount, greaterThan(0.9));
  });
}
