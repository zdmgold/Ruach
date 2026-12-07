import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:ruach/core/ports/pack_storage.dart';

/// [PackStorage] over a `packs` folder inside the app's private folder. A
/// pack is kept as the downloaded gzip file, written to a temporary name and
/// renamed, so an interrupted install never leaves a partial pack.
final class DirectoryPackStorage implements PackStorage {
  DirectoryPackStorage(this._directory);

  /// Opens (and creates) the packs folder.
  static Future<DirectoryPackStorage> open() async {
    final Directory base = await getApplicationSupportDirectory();
    final Directory dir = Directory('${base.path}${Platform.pathSeparator}packs');
    await dir.create(recursive: true);
    return DirectoryPackStorage(dir);
  }

  final Directory _directory;

  File _file(String language) =>
      File('${_directory.path}${Platform.pathSeparator}$language.json.gz');

  @override
  Future<Set<String>> installed() async {
    final Set<String> languages = <String>{};
    if (!await _directory.exists()) return languages;
    await for (final FileSystemEntity e in _directory.list()) {
      if (e is! File) continue;
      final String name = e.uri.pathSegments.last;
      if (name.endsWith('.json.gz')) {
        languages.add(name.substring(0, name.length - '.json.gz'.length));
      }
    }
    return languages;
  }

  @override
  Future<Object?> load(String language) async {
    final File file = _file(language);
    if (!await file.exists()) return null;
    return jsonDecode(utf8.decode(gzip.decode(await file.readAsBytes())));
  }

  @override
  Future<void> install(String language, List<int> bytes) async {
    await _directory.create(recursive: true);
    final File temp = File('${_file(language).path}.part');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(_file(language).path);
  }

  @override
  Future<void> delete(String language) async {
    final File file = _file(language);
    if (await file.exists()) await file.delete();
    final File part = File('${file.path}.part');
    if (await part.exists()) await part.delete();
  }
}
