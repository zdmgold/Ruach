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

  test('the road cart has its own body, not the war chariot\'s', () {
    expect(VehicleModels.isChariot(VehicleKind.roadCart), isTrue);
    expect(
      VehicleModels.chariot(VehicleKind.roadCart, WorldColors.rivalCars[1]),
      'assets/models/chariots/cart_1e7bff.glb',
    );
    final Set<String> bodies = <String>{
      for (final VehicleKind k in <VehicleKind>[VehicleKind.lightChariot, VehicleKind.heavyChariot, VehicleKind.roadCart])
        VehicleModels.chariot(k, WorldColors.playerCar),
    };
    expect(bodies, hasLength(3));
  });

  test('the war chariot is pulled by a pair, the others by one horse', () {
    expect(VehicleModels.horses(VehicleKind.lightChariot), hasLength(1));
    expect(VehicleModels.horses(VehicleKind.heavyChariot), hasLength(2));
    expect(VehicleModels.horses(VehicleKind.roadCart), hasLength(1));
    final List<HorseSlot> pair = VehicleModels.horses(VehicleKind.heavyChariot);
    expect(pair.first.x, -pair.last.x);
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
