import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ruach/app.dart';
import 'package:ruach/app_services.dart';
import 'package:ruach/boot.dart';
import 'package:ruach/core/build_flags.dart';
import 'package:ruach/game3d/race_scene.dart';
import 'package:ruach/screens/routes.dart';

Future<void> main() async {
  final AppServices services = await bootServices();
  runApp(RuachApp(
    services: services,
    initialRoute: readerLook ? Routes.reader : Routes.play,
  ));
  if (threeD) {
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(warmUpRaceScene()));
  }
  final Future<void> Function()? start = services.onStart;
  if (start != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(start()));
  }
}
