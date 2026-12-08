import 'dart:ui';

import 'package:ruach/core/models/vehicle.dart';

/// One horse in a team: its sideways offset and centre along the vehicle in
/// metres, and its scale.
final class HorseSlot {
  const HorseSlot(this.x, this.z, this.scale);
  final double x;
  final double z;
  final double scale;
}

/// Which model file draws which vehicle. Pure mapping, tested without a GPU.
///
/// Chariots are our own design: one file per body colour (`chariot_light_ffc400`
/// and so on) because the colour is baked into the wall. Cars are Kenney's Car
/// Kit (CC0), one model per look, so rivals differ by shape as well as by team.
abstract final class VehicleModels {
  /// The nose points to +Z in every file.
  static const String horse = 'assets/models/horse.glb';

  /// Kenney cars are about 2.8 m long; the simulation's cars are about 5 m.
  static const double carScale = 1.8;

  /// Chariot models include their own wheels, wall and yoke; the horse is added
  /// separately. The horse is 920 units long at scale 1, so this makes it 2.5 m.
  static const double horseScale = 0.0027;

  /// Centre of the horse along the vehicle's length, in metres.
  static const double horseZ = 1.2;

  static bool isChariot(VehicleKind kind) =>
      kind == VehicleKind.lightChariot ||
      kind == VehicleKind.heavyChariot ||
      kind == VehicleKind.roadCart;

  /// Six lowercase hex digits, matching the file names.
  static String hex(Color c) {
    final int rgb = c.toARGB32() & 0xFFFFFF;
    return rgb.toRadixString(16).padLeft(6, '0');
  }

  /// The light chariot, the war chariot (heavy) and the road cart are three
  /// different bodies; the cart's files are `cart_<colour>`.
  static String chariot(VehicleKind kind, Color colour) {
    final String family = switch (kind) {
      VehicleKind.heavyChariot => 'chariot_heavy',
      VehicleKind.roadCart => 'cart',
      _ => 'chariot_light',
    };
    return 'assets/models/chariots/${family}_${hex(colour)}.glb';
  }

  /// The horses that pull each body: one for the light chariot, a pair for the
  /// war chariot, a smaller one for the cart.
  static List<HorseSlot> horses(VehicleKind kind) => switch (kind) {
        VehicleKind.heavyChariot => const <HorseSlot>[
            HorseSlot(-0.5, 1.4, horseScale),
            HorseSlot(0.5, 1.4, horseScale),
          ],
        VehicleKind.roadCart => const <HorseSlot>[HorseSlot(0, 1.3, horseScale * 0.89)],
        _ => const <HorseSlot>[HorseSlot(0, horseZ, horseScale)],
      };

  /// Car looks for each kind. The first is the player's.
  static const Map<VehicleKind, List<String>> cars = <VehicleKind, List<String>>{
    VehicleKind.hatch: <String>['hatchback-sports', 'sedan', 'taxi'],
    VehicleKind.roadster: <String>['race', 'sedan-sports', 'race-future'],
    VehicleKind.utility4x4: <String>['suv', 'suv-luxury'],
  };

  static String car(VehicleKind kind, int variant) {
    final List<String> looks = cars[kind]!;
    return 'assets/models/cars/${looks[variant % looks.length]}.glb';
  }

  /// Every asset path the 3D view can ask for, for tests and preloading.
  static List<String> all(List<Color> colours) => <String>[
        horse,
        for (final VehicleKind k in VehicleKind.values)
          if (isChariot(k))
            for (final Color c in colours) chariot(k, c)
          else
            for (int i = 0; i < cars[k]!.length; i++) car(k, i),
      ];
}
