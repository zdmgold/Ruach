import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:ruach/core/models/bible_books.dart';
import 'package:ruach/core/ports/flags_port.dart';
import 'package:ruach/core/ports/pack_storage.dart';

/// Pack JSON with all 66 books. Every book has two chapters of [versesPer]
/// verses; John 2 holds the sample verses used by search tests.
Map<String, Object?> packJson({
  String language = 'en',
  int versesPer = 3,
  List<String> missing = const <String>[],
}) {
  final Map<String, Object?> books = <String, Object?>{};
  for (final String id in BibleBooks.ids) {
    books[id] = <List<String>>[
      for (int c = 1; c <= 2; c++)
        missing.contains('$id.$c')
            ? <String>[]
            : <String>[for (int v = 1; v <= versesPer; v++) '$id $c:$v text'],
    ];
  }
  (books['John']! as List<List<String>>)[1] = <String>[
    'For God so loved the world',
    '',
    'Café ÉTÉ Jesús',
  ];
  return <String, Object?>{
    'schema': 1,
    'language': language,
    'name': 'Test Bible',
    'missing': missing,
    'books': books,
  };
}

List<int> gzipJson(Object? json) => gzip.encode(utf8.encode(jsonEncode(json)));

String manifestText(Map<String, List<int>> packs, {String notice = 'notices/en.txt'}) =>
    jsonEncode(<String, Object?>{
      'schema': 1,
      'version': 1,
      'packs': <Object?>[
        for (final MapEntry<String, List<int>> e in packs.entries)
          <String, Object?>{
            'language': e.key,
            'name': 'Test ${e.key}',
            'file': '${e.key}.json.gz',
            'bytes': e.value.length,
            'sha256': sha256.convert(e.value).toString(),
            'notice': notice,
          },
      ],
    });

/// A [PacksPort] serving fixed bytes by file name; [offline] makes every call
/// throw, and [corruptNext] serves that many damaged downloads.
final class FakePacks implements PacksPort {
  FakePacks(this.manifest, this.files);

  String manifest;
  final Map<String, List<int>> files;
  bool offline = false;
  int corruptNext = 0;
  int downloads = 0;

  @override
  Future<String> fetchManifest() async {
    if (offline) throw const SocketException('offline');
    return manifest;
  }

  @override
  Future<List<int>> download(Uri url) async {
    if (offline) throw const SocketException('offline');
    downloads++;
    final List<int>? bytes = files[url.pathSegments.last];
    if (bytes == null) throw const HttpException('404');
    if (corruptNext > 0) {
      corruptNext--;
      return <int>[...bytes]..[0] ^= 0xFF;
    }
    return bytes;
  }
}

/// In-memory [PackStorage] over gzip bytes.
final class FakePackStorage implements PackStorage {
  final Map<String, List<int>> bytes = <String, List<int>>{};
  bool failInstall = false;

  @override
  Future<Set<String>> installed() async => bytes.keys.toSet();

  @override
  Future<Object?> load(String language) async {
    final List<int>? b = bytes[language];
    return b == null ? null : jsonDecode(utf8.decode(gzip.decode(b)));
  }

  @override
  Future<void> install(String language, List<int> data) async {
    if (failInstall) throw StateError('disk full');
    bytes[language] = data;
  }

  @override
  Future<void> delete(String language) async => bytes.remove(language);
}
