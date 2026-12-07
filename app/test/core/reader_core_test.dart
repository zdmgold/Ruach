import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/logic/pack_installer.dart';
import 'package:ruach/core/logic/reader_index.dart';
import 'package:ruach/core/models/bible_books.dart';
import 'package:ruach/core/models/bible_pack.dart';
import 'package:ruach/core/models/pack_manifest.dart';
import 'package:ruach/core/models/reader_prefs.dart';

import '../support/pack_fixture.dart';

void main() {
  group('BibleBooks', () {
    test('66 books, Matthew starts the New Testament', () {
      expect(BibleBooks.ids.length, 66);
      expect(BibleBooks.ids.toSet().length, 66);
      expect(BibleBooks.isNewTestament('Mal'), isFalse);
      expect(BibleBooks.isNewTestament('Matt'), isTrue);
      expect(BibleBooks.ids[BibleBooks.newTestamentStart], 'Matt');
    });

    test('next and previous stop at the ends and reject unknown ids', () {
      expect(BibleBooks.next('Rev'), isNull);
      expect(BibleBooks.previous('Gen'), isNull);
      expect(BibleBooks.next('Mal'), 'Matt');
      expect(BibleBooks.previous('Matt'), 'Mal');
      expect(BibleBooks.next('Nope'), isNull);
      expect(BibleBooks.previous('Nope'), isNull);
    });
  });

  group('BiblePack', () {
    test('reads chapters and verses', () {
      final BiblePack pack = BiblePack.tryParse(packJson())!;
      expect(pack.language, 'en');
      expect(pack.chapterCount('Gen'), 2);
      expect(pack.verse('Gen', 1, 2), 'Gen 1:2 text');
      expect(pack.verse('John', 2, 2), isNull, reason: 'absent verse number');
      expect(pack.verse('John', 2, 9), isNull);
      expect(pack.chapter('Gen', 3), isNull);
      expect(pack.chapter('Nope', 1), isNull);
    });

    test('a missing chapter is empty and reported', () {
      final BiblePack pack = BiblePack.tryParse(packJson(language: 'hi', missing: <String>['1Kgs.2']))!;
      expect(pack.chapter('1Kgs', 2), isEmpty);
      expect(pack.isMissing('1Kgs', 2), isTrue);
      expect(pack.isMissing('1Kgs', 1), isFalse);
      expect(pack.isMissing('Gen', 1), isFalse);
    });

    test('anything that is not a usable pack gives null', () {
      expect(BiblePack.tryParse(null), isNull);
      expect(BiblePack.tryParse('x'), isNull);
      expect(BiblePack.tryParse(<String, Object?>{'schema': 2}), isNull);
      final Map<String, Object?> noBooks = packJson()..['books'] = <String, Object?>{};
      expect(BiblePack.tryParse(noBooks), isNull);
      final Map<String, Object?> bad = jsonDecode(jsonEncode(packJson())) as Map<String, Object?>;
      ((bad['books']! as Map<String, Object?>)['Gen']! as List<Object?>)[0] = <Object?>[1, 2];
      expect(BiblePack.tryParse(bad), isNull);
      final Map<String, Object?> noLanguage = packJson()..['language'] = '';
      expect(BiblePack.tryParse(noLanguage), isNull);
    });
  });

  group('ReaderIndex', () {
    final ReaderIndex index = ReaderIndex(BiblePack.tryParse(packJson())!);

    test('finds a verse by any of its words, in Bible order', () {
      final SearchResult r = index.search('world loved');
      expect(r.total, 1);
      expect(r.hits.single.ref.key, 'John.2.1');
      expect(r.hits.single.text, 'For God so loved the world');
    });

    test('ignores case, Latin accents and extra spaces', () {
      expect(index.search('  CAFE   ete ').total, 1);
      expect(index.search('jesus').hits.single.ref.key, 'John.2.3');
      expect(index.search('Jesús').total, 1);
    });

    test('limit caps the hits but not the total; books narrows', () {
      final SearchResult all = index.search('text', limit: 5);
      expect(all.hits.length, 5);
      expect(all.total, greaterThan(100));
      expect(all.hits.first.ref.book, 'Gen');
      final SearchResult only = index.search('text', books: <String>{'Rev'});
      expect(only.hits.every((SearchHit h) => h.ref.book == 'Rev'), isTrue);
      expect(only.total, 6);
    });

    test('an empty or unmatched query gives nothing', () {
      expect(index.search('').total, 0);
      expect(index.search('   ').total, 0);
      expect(index.search('zzzz').total, 0);
    });

    test('fold drops Hebrew points and Arabic vowel marks', () {
      expect(ReaderIndex.fold('בְּרֵאשִׁית'), 'בראשית');
      expect(ReaderIndex.fold('الْحَمْدُ'), 'الحمد');
    });

    test('searches the real English pack within the time budget', () {
      final File file = File('../website/scripture/en.json.gz');
      final BiblePack pack = BiblePack.tryParse(
        jsonDecode(utf8.decode(gzip.decode(file.readAsBytesSync()))),
      )!;
      final ReaderIndex real = ReaderIndex(pack);
      real.search('warm up'); // builds the folded text once
      final Stopwatch watch = Stopwatch()..start();
      final SearchResult r = real.search('faith hope love');
      watch.stop();
      // ignore: avoid_print
      print('search "faith hope love": ${r.total} hits in ${watch.elapsedMilliseconds} ms');
      expect(r.total, greaterThan(0));
      expect(watch.elapsedMilliseconds, lessThan(250));
    });
  });

  group('PackManifest', () {
    test('keeps complete entries and drops incomplete ones', () {
      final PackManifest m = PackManifest.tryParse(jsonEncode(<String, Object?>{
        'schema': 1,
        'packs': <Object?>[
          <String, Object?>{'language': 'en', 'file': 'en.json.gz', 'bytes': 10, 'sha256': 'a' * 64},
          <String, Object?>{'language': 'es', 'file': 'es.json.gz', 'bytes': 10, 'sha256': 'short'},
          <String, Object?>{'language': 'fr', 'file': 'fr.json.gz', 'bytes': 0, 'sha256': 'b' * 64},
          'junk',
        ],
      }))!;
      expect(m.packs.map((PackEntry e) => e.language), <String>['en']);
      expect(m.entryFor('en')!.sha256, 'a' * 64);
      expect(m.entryFor('es'), isNull);
    });

    test('not a version 1 manifest gives null', () {
      expect(PackManifest.tryParse('not json'), isNull);
      expect(PackManifest.tryParse('{"schema":2,"packs":[]}'), isNull);
      expect(PackManifest.tryParse('[]'), isNull);
    });
  });

  group('ReaderPrefs', () {
    test('round trips and repairs bad values', () {
      const ReaderPrefs p = ReaderPrefs(
        language: 'de', textStep: 4, paper: ReaderPaper.sepia, book: 'Ps', chapter: 23,
      );
      expect(ReaderPrefs.fromJson(p.toJson()), p);
      final ReaderPrefs bad = ReaderPrefs.fromJson(<String, Object?>{
        'language': '', 'textStep': 99, 'paper': 'neon', 'book': 'Zzz', 'chapter': -4,
      });
      expect(bad.language, isNull);
      expect(bad.textStep, ReaderPrefs.maxTextStep);
      expect(bad.paper, ReaderPaper.light);
      expect(bad.book, 'John');
      expect(bad.chapter, 1);
      expect(ReaderPrefs.fromJson(null), const ReaderPrefs());
    });

    test('text scale grows with the step', () {
      expect(ReaderPrefs.textScales.length, ReaderPrefs.maxTextStep + 1);
      expect(const ReaderPrefs(textStep: 0).textScale, lessThan(const ReaderPrefs(textStep: 4).textScale));
    });
  });

  group('PackInstaller', () {
    final List<int> en = gzipJson(packJson());
    late FakePacks packs;
    late FakePackStorage storage;
    late PackInstaller installer;

    setUp(() {
      packs = FakePacks(
        manifestText(<String, List<int>>{'en': en}),
        <String, List<int>>{'en.json.gz': en, 'en.txt': utf8.encode('notice text')},
      );
      storage = FakePackStorage();
      installer = PackInstaller(
        port: packs,
        storage: storage,
        base: Uri.parse('https://example.test/scripture/'),
      );
    });

    test('downloads, verifies and installs', () async {
      expect(await installer.install('en'), PackInstallResult.installed);
      expect(storage.bytes['en'], en);
    });

    test('no connection for the manifest or the file reports offline', () async {
      packs.offline = true;
      expect(await installer.install('en'), PackInstallResult.offline);
      packs.offline = false;
      packs.files.remove('en.json.gz');
      expect(await installer.install('en'), PackInstallResult.offline);
      expect(storage.bytes, isEmpty);
    });

    test('a language that is not listed is unavailable', () async {
      expect(await installer.install('fr'), PackInstallResult.unavailable);
    });

    test('one damaged download is retried once and then installs', () async {
      packs.corruptNext = 1;
      expect(await installer.install('en'), PackInstallResult.installed);
      expect(packs.downloads, 2);
    });

    test('two damaged downloads discard the file and report corrupt', () async {
      packs.corruptNext = 2;
      expect(await installer.install('en'), PackInstallResult.corrupt);
      expect(storage.bytes, isEmpty);
    });

    test('a file with the right hash that is not a pack is removed', () async {
      final List<int> junk = gzipJson(<String, Object?>{'hello': 1});
      packs
        ..manifest = manifestText(<String, List<int>>{'en': junk})
        ..files['en.json.gz'] = junk;
      expect(await installer.install('en'), PackInstallResult.corrupt);
      expect(storage.bytes, isEmpty);
    });

    test('a storage failure reports corrupt and leaves nothing behind', () async {
      storage.failInstall = true;
      expect(await installer.install('en'), PackInstallResult.corrupt);
      expect(storage.bytes, isEmpty);
    });

    test('a bad manifest reports offline', () async {
      packs.manifest = 'nonsense';
      expect(await installer.install('en'), PackInstallResult.offline);
      expect(await installer.manifest(), isNull);
    });

    test('the notice text is fetched, or null when it cannot be', () async {
      final PackEntry entry = (await installer.manifest())!.entryFor('en')!;
      expect(await installer.notice(entry), 'notice text');
      packs.offline = true;
      expect(await installer.notice(entry), isNull);
    });
  });
}
