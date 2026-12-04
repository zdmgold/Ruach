import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Flutter GPU is switched on for Android and iOS (the 3D scene needs it)', () {
    expect(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      contains('io.flutter.embedding.android.EnableFlutterGPU'),
    );
    expect(File('ios/Runner/Info.plist').readAsStringSync(), contains('FLTEnableFlutterGPU'));
  });

  test('the app stays portrait on iOS', () {
    final String plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, isNot(contains('UIInterfaceOrientationLandscape')));
  });
}
