import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/logic/pack_installer.dart';
import 'package:ruach/core/logic/progress_codec.dart';
import 'package:ruach/core/models/progress.dart';
import 'package:ruach/core/models/reader_prefs.dart';
import 'package:ruach/core/models/verse.dart';
import 'package:ruach/core/ports/flags_port.dart';
import 'package:ruach/providers/bookmark_provider.dart';
import 'package:ruach/providers/flags_provider.dart';
import 'package:ruach/providers/progress_provider.dart';
import 'package:ruach/providers/reader_provider.dart';

import '../support/fakes.dart';
import '../support/pack_fixture.dart';

void main() {
  group('ReaderProvider', () {
    late FakePacks packs;
    late FakePackStorage storage;
    late FakeKeyValueStore store;
    late FakeFlags flagsPort;
    late FlagsProvider flags;
    late String appLanguage;
    final List<String> errors = <String>[];

    ReaderProvider make() => ReaderProvider(
          installer: PackInstaller(
            port: packs,
            storage: storage,
            base: Uri.parse('https://example.test/scripture/'),
          ),
          storage: storage,
          store: store,
          flags: flags,
          appLanguage: () => appLanguage,
          onError: errors.add,
        );

    setUp(() {
      final List<int> en = gzipJson(packJson());
      final List<int> es = gzipJson(packJson(language: 'es'));
      packs = FakePacks(
        manifestText(<String, List<int>>{'en': en, 'es': es}),
        <String, List<int>>{'en.json.gz': en, 'es.json.gz': es},
      );
      storage = FakePackStorage();
      store = FakeKeyValueStore();
      flagsPort = FakeFlags();
      flags = FlagsProvider(flagsPort);
      appLanguage = 'en';
      errors.clear();
    });

    test('starts with no pack and follows the app language', () async {
      final ReaderProvider r = make();
      await r.load();
      expect(r.needsPack, isTrue);
      expect(r.language, 'en');
      appLanguage = 'es';
      expect(r.language, 'es');
    });

    test('download installs, opens the pack and reports installed', () async {
      final ReaderProvider r = make();
      await r.load();
      expect(await r.download(), PackInstallResult.installed);
      expect(r.needsPack, isFalse);
      expect(r.installed, <String>{'en'});
      expect(r.index, isNotNull);
      expect(r.lastResult, PackInstallResult.installed);
    });

    test('the reader language is separate and its pack is opened', () async {
      final ReaderProvider r = make();
      await r.load();
      await r.setLanguage('es');
      expect(r.language, 'es');
      appLanguage = 'de';
      expect(r.language, 'es');
      expect(r.needsPack, isTrue);
      await r.download();
      expect(r.pack!.language, 'es');
    });

    test('offline keeps the reader usable and offers a retry', () async {
      final ReaderProvider r = make();
      await r.load();
      packs.offline = true;
      expect(await r.download(), PackInstallResult.offline);
      expect(r.downloading, isFalse);
      packs.offline = false;
      expect(await r.download(), PackInstallResult.installed);
    });

    test('the remote switch turns downloads off', () async {
      flagsPort.flags = const RemoteFlags(readerDownloadEnabled: false);
      await flags.load();
      final ReaderProvider r = make();
      await r.load();
      expect(r.downloadAllowed, isFalse);
      expect(await r.download(), PackInstallResult.unavailable);
      expect(packs.downloads, 0);
    });

    test('an installed pack opens on the next start', () async {
      final ReaderProvider first = make();
      await first.load();
      await first.download();
      final ReaderProvider again = make();
      await again.load();
      expect(again.needsPack, isFalse);
    });

    test('a damaged pack is removed so the download is offered again', () async {
      storage.bytes['en'] = gzipJson(<String, Object?>{'x': 1});
      final ReaderProvider r = make();
      await r.load();
      expect(r.needsPack, isTrue);
      expect(r.installed, isEmpty);
      expect(storage.bytes, isEmpty);
    });

    test('deleting the open pack closes it', () async {
      final ReaderProvider r = make();
      await r.load();
      await r.download();
      await r.deletePack('en');
      expect(r.needsPack, isTrue);
      expect(r.installed, isEmpty);
    });

    test('opening clamps to the book and moves across books at the ends', () async {
      final ReaderProvider r = make();
      await r.load();
      await r.download();
      r.open('Gen', 99);
      expect((r.book, r.chapter), ('Gen', 2));
      r.nextChapter();
      expect((r.book, r.chapter), ('Exod', 1));
      r.previousChapter();
      expect((r.book, r.chapter), ('Gen', 2));
      r.open('Gen', 1);
      expect(r.hasPrevious, isFalse);
      r.previousChapter();
      expect((r.book, r.chapter), ('Gen', 1));
      r.open('Rev', 2);
      expect(r.hasNext, isFalse);
      r.open('Nope', 1);
      expect(r.book, 'John');
    });

    test('opening from a verse card remembers the verse once', () async {
      final ReaderProvider r = make();
      await r.load();
      await r.download();
      r.openRef(const VerseRef(book: 'Ps', chapter: 2, verse: 3));
      expect((r.book, r.chapter), ('Ps', 2));
      expect(r.takeFocusVerse(), 3);
      expect(r.takeFocusVerse(), isNull);
    });

    test('text size, paper and position are saved and restored', () async {
      final ReaderProvider r = make();
      await r.load();
      r.setTextStep(4);
      r.setPaper(ReaderPaper.sepia);
      r.open('Ps', 23);
      await r.flush();
      expect(jsonDecode(store.values[ReaderProvider.storageKey]!), containsPair('paper', 'sepia'));
      final ReaderProvider again = make();
      await again.load();
      expect(again.prefs.textStep, 4);
      expect(again.prefs.paper, ReaderPaper.sepia);
      expect(again.book, 'Ps');
    });

    test('damaged saved settings leave the defaults', () async {
      store.values[ReaderProvider.storageKey] = '{{{';
      final ReaderProvider r = make();
      await r.load();
      expect(r.prefs, const ReaderPrefs());
      expect(errors, isNotEmpty);
    });
  });

  group('BookmarkProvider', () {
    late ProgressProvider progress;
    late BookmarkProvider marks;
    const VerseRef john = VerseRef(book: 'John', chapter: 3, verse: 16);
    const VerseRef gen = VerseRef(book: 'Gen', chapter: 1, verse: 1);

    setUp(() async {
      progress = ProgressProvider(ProgressRepository(FakeFileStore()));
      await progress.load();
      marks = BookmarkProvider(progress);
    });

    test('toggling a bookmark adds then removes it', () async {
      await marks.toggleBookmark('en', john);
      expect(marks.isBookmarked('en', john), isTrue);
      expect(marks.isBookmarked('es', john), isFalse, reason: 'marks belong to a translation');
      await marks.toggleBookmark('en', john);
      expect(marks.isBookmarked('en', john), isFalse);
    });

    test('bookmarks list in Bible order for one language', () async {
      await marks.toggleBookmark('en', john);
      await marks.toggleBookmark('en', gen);
      await marks.toggleBookmark('es', john);
      expect(marks.bookmarks('en').map((VerseRef r) => r.key), <String>['Gen.1.1', 'John.3.16']);
      expect(marks.bookmarks('es').single.key, 'John.3.16');
      expect(marks.bookmarks('de'), isEmpty);
    });

    test('highlights set, change colour, and clear on the same colour', () async {
      await marks.toggleHighlight('en', john, 1);
      expect(marks.highlightOf('en', john), 1);
      await marks.toggleHighlight('en', john, 2);
      expect(marks.highlightOf('en', john), 2);
      await marks.toggleHighlight('en', john, 2);
      expect(marks.highlightOf('en', john), isNull);
      await marks.toggleHighlight('en', john, 99);
      expect(marks.highlightOf('en', john), highlightColorCount - 1);
    });

    test('marks are saved with the progress file', () async {
      final FakeFileStore files = FakeFileStore();
      final ProgressProvider p = ProgressProvider(ProgressRepository(files));
      await p.load();
      await BookmarkProvider(p).toggleBookmark('en', john);
      await p.flush();
      final ProgressProvider again = ProgressProvider(ProgressRepository(files));
      await again.load();
      expect(BookmarkProvider(again).isBookmarked('en', john), isTrue);
      expect(again.value, isA<Progress>());
    });

    test('MarkKey ignores keys of other languages and junk', () {
      expect(MarkKey.refIn('en', 'es:John.3.16'), isNull);
      expect(MarkKey.refIn('en', 'en:junk'), isNull);
      expect(MarkKey.refIn('en', 'en:John.3.16')!.verse, 16);
    });
  });
}
