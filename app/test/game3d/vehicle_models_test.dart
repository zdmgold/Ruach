import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/models/vehicle.dart';
import 'package:ruach/game3d/vehicle_models.dart';
import 'package:ruach/theme/tokens.dart';

void main() {
  final List<Color> colours = <Color>[WorldColors.playerCar, ...WorldColors.rivalCars];

  test('every model file the 3D view can ask for exists on disk', () {
    for (final String path in VehicleModels.all(colours)) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  test('hex matches the chariot file names', () {
    expect(VehicleModels.hex(WorldColors.playerCar), 'ffc400');
    expect(
      VehicleModels.chariot(VehicleKind.heavyChariot, WorldColors.rivalCars[1]),
      'assets/models/chariots/chariot_heavy_1e7bff.glb',
    );
  });

  test('the road cart is a heavy chariot, not a truck', () {
    expect(VehicleModels.isChariot(VehicleKind.roadCart), isTrue);
    expect(
      VehicleModels.chariot(VehicleKind.roadCart, WorldColors.rivalCars[1]),
      'assets/models/chariots/chariot_heavy_1e7bff.glb',
    );
  });

  test('every vehicle kind has a model', () {
    for (final VehicleKind k in VehicleKind.values) {
      if (VehicleModels.isChariot(k)) continue;
      expect(VehicleModels.cars[k], isNotEmpty, reason: '$k');
    }
  });

  test('car looks wrap around for any rival index', () {
    expect(VehicleModels.car(VehicleKind.utility4x4, 5), VehicleModels.car(VehicleKind.utility4x4, 1));
  });
}
