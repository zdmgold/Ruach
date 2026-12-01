import 'package:ruach/core/models/race_config.dart';

/// What the player chose to watch videos for before a race. Each video adds
/// one level and there is no cap. Turbo start and Fast fill are given to every
/// rival at the same strength, so the race stays as close as it was; Gold rush
/// only changes the points.
final class PowerUps {
  const PowerUps({this.turbo = 0, this.fastFill = 0, this.goldRush = 0})
      : assert(turbo >= 0 && fastFill >= 0 && goldRush >= 0, 'levels are not negative');

  static const PowerUps none = PowerUps();

  /// Boost segments each level of Turbo start gives at the start.
  static const double turboPerLevel = 0.5;

  /// Extra boost-meter fill speed each level of Fast fill gives.
  static const double fillPerLevel = 0.2;

  final int turbo;
  final int fastFill;
  final int goldRush;

  bool get isNone => turbo == 0 && fastFill == 0 && goldRush == 0;

  /// Boost the car starts with, in meter segments.
  double get startingBoost => turbo * turboPerLevel;

  /// Multiplies how fast the boost meter fills.
  double get fillMultiplier => 1 + fastFill * fillPerLevel;

  /// Multiplies the points for golden drops and full lines.
  int get pointsMultiplier => 1 + goldRush;

  /// Modes with rivals to give the same power-ups to. Daily, Weekly, Time Trial
  /// and Escape Run stay the same for everyone.
  static bool allowedIn(RaceMode mode) =>
      mode == RaceMode.journey || mode == RaceMode.quickRace || mode == RaceMode.elimination;

  PowerUps add({int turbo = 0, int fastFill = 0, int goldRush = 0}) => PowerUps(
        turbo: this.turbo + turbo,
        fastFill: this.fastFill + fastFill,
        goldRush: this.goldRush + goldRush,
      );

  @override
  bool operator ==(Object other) =>
      other is PowerUps && other.turbo == turbo && other.fastFill == fastFill && other.goldRush == goldRush;

  @override
  int get hashCode => Object.hash(turbo, fastFill, goldRush);
}
