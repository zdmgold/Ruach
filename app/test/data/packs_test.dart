import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

const List<String> _languages = <String>[
  'en', 'es', 'fr', 'de', 'pt_BR', 'ar', 'hi', 'ja', 'ko', 'zh_Hans', 'he',
];

const String _dir = '../website/scripture';

void main() {
  final Map<String, Object?> manifest = jsonDecode(
    File('$_dir/manifest.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final List<Map<String, Object?>> packs =
      (manifest['packs']! as List<Object?>).cast<Map<String, Object?>>();

  test('the manifest lists the 11 languages once each', () {
    expect(
      packs.map((Map<String, Object?> p) => p['language']).toList(),
      _languages,
    );
  });

  for (final String language in _languages) {
    group(language, () {
      final Map<String, Object?> entry = packs.firstWhere(
        (Map<String, Object?> p) => p['language'] == language,
      );
      final File file = File('$_dir/${entry['file']}');

      test('the pack matches its manifest size and SHA-256', () {
        final List<int> bytes = file.readAsBytesSync();
        expect(bytes.length, entry['bytes']);
        expect(sha256.convert(bytes).toString(), entry['sha256']);
        expect(bytes.length, lessThan(25 * 1024 * 1024));
      });

      test('the pack has 66 books and the manifest verse count', () {
        final Map<String, Object?> pack = jsonDecode(
          utf8.decode(gzip.decode(file.readAsBytesSync())),
        ) as Map<String, Object?>;
        expect(pack['schema'], 1);
        expect(pack['language'], language);
        final Map<String, Object?> books = pack['books']! as Map<String, Object?>;
        expect(books.length, 66);
        int verses = 0;
        for (final Object? chapters in books.values) {
          for (final Object? chapter in chapters! as List<Object?>) {
            for (final Object? text in chapter! as List<Object?>) {
              if ((text! as String).isNotEmpty) verses++;
            }
          }
        }
        expect(verses, entry['verses']);
        expect(pack['missing'], entry['missing']);
      });

      test('the notice ships beside the pack', () {
        expect(File('$_dir/${entry['notice']}').readAsStringSync(), isNotEmpty);
      });
    });
  }

  test('only Hindi has a missing chapter, and it is 1 Kings 18', () {
    for (final Map<String, Object?> p in packs) {
      expect(
        p['missing'],
        p['language'] == 'hi' ? <String>['1Kgs.18'] : <String>[],
        reason: '${p['language']}',
      );
    }
  });
}
