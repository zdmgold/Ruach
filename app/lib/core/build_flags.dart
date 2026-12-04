/// True in the test APK (built with `--dart-define=RUACH_TEST=true`): the
/// result screen then shows a small line of race statistics. Never set in a
/// store build.
const bool testBuild = bool.fromEnvironment('RUACH_TEST');

/// True in the 3D build (`--dart-define=RUACH_3D=true`): the race screen then
/// draws the 3D scene instead of the 2D Flame game and runs in landscape. The
/// switch goes once 3D replaces 2D completely.
const bool threeD = bool.fromEnvironment('RUACH_3D');

/// Test APK only: `--dart-define=RUACH_LOOK=escape` starts the first race as an
/// Escape Run on the Red Sea track, so the pursuit wall can be checked by eye.
const String testLook = String.fromEnvironment('RUACH_LOOK');
