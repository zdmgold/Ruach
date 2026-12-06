/// Fixed facts about the app that more than one layer needs.
abstract final class AppConfig {
  static const String appName = 'Ruach';
  static const String storeTitle = 'Ruach: Bible Car Racing Game';
  static const String applicationId = 'com.zdmgold.ruach';

  /// Shown in Settings and on the website; also the target of "email the log".
  static const String supportEmail = 'stmakarios@gmail.com';

  /// The site address, with no trailing slash. If it were empty, remote flags
  /// would not be fetched and safe defaults would apply.
  static const String siteBase = 'https://ruach.zdmgold.workers.dev';

  /// The privacy policy page, or empty until [siteBase] is set.
  static String get privacyUrl => siteBase.isEmpty ? '' : '$siteBase/privacy';

  /// The static flags file on the site, or empty when [siteBase] is empty.
  static String get flagsUrl => siteBase.isEmpty ? '' : '$siteBase/flags.json';

  /// The Bible pack manifest (phase 8), or empty when [siteBase] is empty.
  static String get packManifestUrl =>
      siteBase.isEmpty ? '' : '$siteBase/scripture/manifest.json';
}
