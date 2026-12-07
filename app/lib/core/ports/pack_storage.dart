/// Where installed Bible packs are kept. The adapter
/// (platform/pack_storage.dart) writes files in the app's private folder and
/// handles compression; core only sees decoded JSON and the downloaded bytes.
abstract interface class PackStorage {
  /// Languages that have an installed pack.
  Future<Set<String>> installed();

  /// The decoded JSON of an installed pack, or null when none is installed.
  /// May throw if the file is unreadable.
  Future<Object?> load(String language);

  /// Keeps the verified gzip [bytes] as the pack for [language], atomically:
  /// an interrupted install never leaves a half-written pack.
  Future<void> install(String language, List<int> bytes);

  /// Removes the pack; does nothing if it is not installed.
  Future<void> delete(String language);
}
