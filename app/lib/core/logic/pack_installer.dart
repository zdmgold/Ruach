import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:ruach/core/models/bible_pack.dart';
import 'package:ruach/core/models/pack_manifest.dart';
import 'package:ruach/core/ports/flags_port.dart';
import 'package:ruach/core/ports/pack_storage.dart';

/// How an install attempt ended.
enum PackInstallResult {
  /// The pack is verified and kept.
  installed,

  /// The manifest or the file could not be fetched (no connection, server
  /// error). Nothing was kept; the player can retry.
  offline,

  /// The downloaded file failed its size or SHA-256 check twice, or could not
  /// be read as a pack. It was discarded.
  corrupt,

  /// No pack for that language is listed in the manifest.
  unavailable,
}

/// Downloads a pack, verifies it against the manifest, and installs it
/// (blueprint section 5). A failed check discards the file and tries once
/// more before reporting [PackInstallResult.corrupt] (error taxonomy:
/// system-caused, recoverable).
final class PackInstaller {
  PackInstaller({
    required PacksPort port,
    required PackStorage storage,
    required Uri base,
  })  : _port = port,
        _storage = storage,
        _base = base;

  final PacksPort _port;
  final PackStorage _storage;

  /// The folder that holds `manifest.json` and the packs, ending in `/`.
  final Uri _base;

  /// The manifest, or null when it cannot be fetched or read.
  Future<PackManifest?> manifest() async {
    try {
      return PackManifest.tryParse(await _port.fetchManifest());
    } on Object {
      return null;
    }
  }

  /// The licence notice text for [entry], or null when unavailable.
  Future<String?> notice(PackEntry entry) async {
    if (entry.notice.isEmpty) return null;
    try {
      final List<int> bytes = await _port.download(_base.resolve(entry.notice));
      return utf8.decode(bytes);
    } on Object {
      return null;
    }
  }

  Future<PackInstallResult> install(String language) async {
    final PackManifest? manifest = await this.manifest();
    if (manifest == null) return PackInstallResult.offline;
    final PackEntry? entry = manifest.entryFor(language);
    if (entry == null) return PackInstallResult.unavailable;
    for (int attempt = 0; attempt < 2; attempt++) {
      final List<int> bytes;
      try {
        bytes = await _port.download(_base.resolve(entry.file));
      } on Object {
        return PackInstallResult.offline;
      }
      if (bytes.length != entry.bytes || sha256.convert(bytes).toString() != entry.sha256) {
        continue;
      }
      try {
        await _storage.install(language, bytes);
        if (BiblePack.tryParse(await _storage.load(language)) == null) {
          await _storage.delete(language);
          continue;
        }
        return PackInstallResult.installed;
      } on Object {
        await _storage.delete(language).catchError((Object _) {});
        return PackInstallResult.corrupt;
      }
    }
    return PackInstallResult.corrupt;
  }
}
