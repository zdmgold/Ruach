import 'package:ruach/core/models/race_config.dart';
import 'package:ruach/core/models/vec2.dart';
import 'package:ruach/providers/race_provider.dart';

/// Route names. The full router (which screen each name builds, and the
/// transitions) is assembled in the app shell (batch p6a); screens only push
/// these names.
abstract final class Routes {
  static const String home = '/';
  static const String garage = '/garage';
  static const String settings = '/settings';
  static const String verseLibrary = '/verses';
  static const String language = '/settings/language';

  /// The Bible reader and its book, chapter and search screens.
  static const String reader = '/reader';
  static const String readerNav = '/reader/books';
  static const String readerSearch = '/reader/search';
  static const String tiltCalibration = '/settings/tilt';
  static const String licenses = '/settings/licenses';
  static const String upgrade = '/upgrade';
  static const String onboarding = '/onboarding';

  /// The entry screen of a mode (Journey map, track picker, and so on).
  /// Argument: [ModeArgs].
  static const String mode = '/mode';

  /// A track's introduction before a race. Argument: [TrackIntroArgs].
  static const String trackIntro = '/track-intro';

  /// The vehicle and power-up screen before a race started from a menu.
  static const String beforeRace = '/before-race';

  /// Today's Daily Run: setup, attempts, streak, reminder and verse.
  static const String dailyRun = '/daily';

  /// Straight into a race with the saved vehicle: no introduction screen.
  /// Optional argument: [PlayArgs]; without it, the next Journey track.
  static const String play = '/play';

  /// The race itself. Argument: [RaceArgs].
  static const String race = '/race';

  /// The result of the race that just finished.
  static const String result = '/result';
}

final class ModeArgs {
  const ModeArgs(this.mode);

  final RaceMode mode;
}

final class PlayArgs {
  const PlayArgs({required this.mode, required this.trackId});

  final RaceMode mode;
  final String trackId;
}

final class TrackIntroArgs {
  const TrackIntroArgs({
    required this.mode,
    required this.trackId,
    this.weeklyIndex,
  });

  final RaceMode mode;
  final String trackId;

  /// For the Weekly Circuit: which day's race, 0 to 6.
  final int? weeklyIndex;
}

final class RaceArgs {
  const RaceArgs({
    required this.config,
    this.wind = Vec2.zero,
    this.startingBoost = 0,
    this.weekly,
  });

  final RaceConfig config;

  /// Wind for the Daily Run; zero otherwise.
  final Vec2 wind;

  /// Set for a Weekly Circuit race so its time is saved against its day.
  final WeeklySlot? weekly;

  /// 0 to 1, from the "start with extra boost" reward.
  final double startingBoost;
}
