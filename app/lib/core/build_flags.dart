/// True in the test APK (built with `--dart-define=RUACH_TEST=true`): the
/// result screen then shows a small line of race statistics. Never set in a
/// store build.
const bool testBuild = bool.fromEnvironment('RUACH_TEST');
