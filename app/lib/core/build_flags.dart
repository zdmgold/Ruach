/// True in the test APK (built with `--dart-define=RUACH_TEST=true`): the
/// result screen then shows a small line of race statistics. Never set in a
/// store build.
const bool testBuild = bool.fromEnvironment('RUACH_TEST');

/// False in a store build whose store has no purchases yet
/// (`--dart-define=RUACH_NO_PURCHASES=true`, the Amazon Appstore build): the
/// Remove ads and Restore purchase rows are then not shown at all.
const bool purchasesAvailable = !bool.fromEnvironment('RUACH_NO_PURCHASES');

/// True in the 3D build (`--dart-define=RUACH_3D=true`): the race screen then
/// draws the 3D scene instead of the 2D Flame game and runs in landscape. The
/// switch goes once 3D replaces 2D completely.
const bool threeD = bool.fromEnvironment('RUACH_3D');

/// Test APK only: `--dart-define=RUACH_LOOK=escape` starts the first race as an
/// Escape Run on the Red Sea track, so the pursuit wall can be checked by eye.
/// `RUACH_LOOK=track:7` starts a quick race on track 7 with the AI driving the
/// player. `RUACH_LOOK=reader` opens the Bible reader first and fetches the packs from
/// the repository's `three-d` branch (the website is not deployed from it).
const String testLook = String.fromEnvironment('RUACH_LOOK');

/// True in a test APK started with `RUACH_LOOK=reader`.
const bool readerLook = testBuild && testLook == 'reader';
