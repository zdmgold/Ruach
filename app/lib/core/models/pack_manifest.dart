import 'dart:convert';

import 'package:ruach/core/models/json_read.dart';

/// One downloadable Bible pack as listed in `manifest.json`.
final class PackEntry {
  const PackEntry({
    required this.language,
    required this.name,
    required this.file,
    required this.bytes,
    required this.sha256,
    required this.notice,
  });

  final String language;
  final String name;

  /// File name beside the manifest, for example `en.json.gz`.
  final String file;
  final int bytes;

  /// Lower-case hex SHA-256 of the file.
  final String sha256;

  /// Path of the licence notice relative to the manifest.
  final String notice;
}

/// The pack index. Entries that are incomplete are dropped, so a damaged
/// manifest never offers a pack that cannot be verified.
final class PackManifest {
  const PackManifest(this.packs);

  /// Reads manifest text. Returns null when it is not a version 1 manifest.
  static PackManifest? tryParse(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return null;
    }
    final Map<String, Object?> root = asJsonMap(json);
    if (readInt(root['schema'], 0) != 1) return null;
    final List<PackEntry> packs = <PackEntry>[];
    for (final Object? raw in asJsonList(root['packs'])) {
      final Map<String, Object?> m = asJsonMap(raw);
      final String language = readString(m['language'], '');
      final String file = readString(m['file'], '');
      final String sha = readString(m['sha256'], '');
      final int bytes = readInt(m['bytes'], 0);
      if (language.isEmpty || file.isEmpty || sha.length != 64 || bytes <= 0) continue;
      packs.add(PackEntry(
        language: language,
        name: readString(m['name'], language),
        file: file,
        bytes: bytes,
        sha256: sha.toLowerCase(),
        notice: readString(m['notice'], ''),
      ));
    }
    return PackManifest(List<PackEntry>.unmodifiable(packs));
  }

  final List<PackEntry> packs;

  PackEntry? entryFor(String language) {
    for (final PackEntry e in packs) {
      if (e.language == language) return e;
    }
    return null;
  }
}
