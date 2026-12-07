import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/models/reader_prefs.dart';
import 'package:ruach/core/models/verse.dart';
import 'package:ruach/screens/reader_nav_screen.dart';
import 'package:ruach/screens/reader_screen.dart';
import 'package:ruach/screens/reader_search_screen.dart';
import 'package:ruach/screens/routes.dart';
import 'package:ruach/screens/settings_screen.dart';
import 'package:ruach/theme/tokens.dart';

import '../support/pack_fixture.dart';
import '../support/scope_host.dart';

void _size(WidgetTester tester, {double width = 400}) {
  tester.view.physicalSize = Size(width, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// A scope whose English pack is already installed.
Future<TestScope> _installed({List<String> missing = const <String>[]}) async {
  final TestScope s = TestScope();
  s.packStorage.bytes['en'] = gzipJson(packJson(missing: missing));
  return s;
}

void main() {
  const VerseRef john22 = VerseRef(book: 'John', chapter: 2, verse: 3);

  group('download prompt', () {
    testWidgets('nothing is fetched until Download is tapped, then the chapter opens', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = TestScope();
      await tester.pumpWidget(s.app(const ReaderScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Download the Bible'), findsOneWidget);
      expect(s.packs.downloads, 0);
      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();

      expect(s.packs.downloads, 1);
      expect(find.text('John 1'), findsOneWidget);
      expect(find.textContaining('John 1:1 text', findRichText: true), findsOneWidget);
    });

    testWidgets('offline says so and offers Try again', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = TestScope();
      s.packs.offline = true;
      await tester.pumpWidget(s.app(const ReaderScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();
      expect(find.text('The download could not be reached. Check your connection and try again.'), findsOneWidget);
      s.packs.offline = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('John 1'), findsOneWidget);
    });

    testWidgets('choosing another reading language changes what is offered', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = TestScope();
      await tester.pumpWidget(s.app(const ReaderScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Español'));
      await tester.pumpAndSettle();
      expect(s.reader.language, 'es');
    });
  });

  group('reading', () {
    testWidgets('verses show their numbers, and absent verse numbers are skipped', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      s.reader.open('John', 2);
      await tester.pumpWidget(s.app(const ReaderScreen()));
      await tester.pumpAndSettle();

      expect(find.text('John 2'), findsOneWidget);
      expect(find.textContaining('For God so loved the world', findRichText: true), findsOneWidget);
      expect(find.textContaining('Café', findRichText: true), findsOneWidget);
      expect(find.textContaining('2 ', findRichText: true), findsNothing, reason: 'verse 2 is absent');
    });

    testWidgets('Next and Previous move between chapters, and stop at the ends', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      s.reader.open('Gen', 1);
      await tester.pumpWidget(s.app(const ReaderScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Genesis 2'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Exodus 1'), findsOneWidget);
      await tester.tap(find.text('Previous'));
      await tester.pumpAndSettle();
      expect(find.text('Genesis 2'), findsOneWidget);
    });

    testWidgets('a chapter the source lacks says so', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed(missing: <String>['John.1']);
      await tester.pumpWidget(s.app(const ReaderScreen()));
      await tester.pumpAndSettle();
      expect(find.text('This chapter is not available in this translation.'), findsOneWidget);
    });

    testWidgets('a verse card opens the chapter at its verse, selected', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      s.reader.openRef(john22);
      await tester.pumpWidget(s.app(const ReaderScreen()));
      await tester.pumpAndSettle();
      expect(find.text('John 2'), findsOneWidget);
      expect(find.text('Bookmark'), findsOneWidget, reason: 'the verse is selected');
    });
  });

  group('verse actions', () {
    testWidgets('bookmark and highlight are saved against the reading language', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      await tester.pumpWidget(s.app(const ReaderScreen()));
      await tester.pumpAndSettle();
      const VerseRef ref = VerseRef(book: 'John', chapter: 1, verse: 2);

      await tester.tap(find.textContaining('John 1:2 text', findRichText: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bookmark'));
      await tester.pumpAndSettle();
      expect(s.bookmarks.isBookmarked('en', ref), isTrue);
      expect(find.text('Remove bookmark'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Highlight green'));
      await tester.pumpAndSettle();
      expect(s.bookmarks.highlightOf('en', ref), 1);
      await tester.tap(find.bySemanticsLabel('Highlight green'));
      await tester.pumpAndSettle();
      expect(s.bookmarks.highlightOf('en', ref), isNull);

      await tester.tap(find.text('Remove bookmark'));
      await tester.pumpAndSettle();
      expect(s.bookmarks.isBookmarked('en', ref), isFalse);
    });

    testWidgets('the four colours sit in one row on a narrow phone', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final TestScope s = await _installed();
      await tester.pumpWidget(s.app(const ReaderScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('John 1:1 text', findRichText: true));
      await tester.pumpAndSettle();

      final List<double> rows = <double>[
        for (final String c in <String>['yellow', 'green', 'blue', 'pink'])
          tester.getCenter(find.bySemanticsLabel('Highlight $c')).dy,
      ];
      expect(rows.toSet().length, 1, reason: 'one row: $rows');
      expect(tester.getSize(find.bySemanticsLabel('Highlight pink')).width, 48);
    });

    testWidgets('Share is hidden when the shell supplies none', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      await tester.pumpWidget(s.app(const ReaderScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('John 1:1 text', findRichText: true));
      await tester.pumpAndSettle();
      expect(find.text('Bookmark'), findsOneWidget);
      expect(find.text('Share'), findsNothing);
    });

    testWidgets('Share sends the verse with its reference', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      String? shared;
      await tester.pumpWidget(s.app(ReaderScreen(onShare: (String t) async {
        shared = t;
        return true;
      })));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('John 1:1 text', findRichText: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pump();
      expect(shared, '“John 1:1 text” John 1:1');
    });
  });

  group('page and text', () {
    testWidgets('warm paper and larger text are applied and remembered', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      await tester.pumpWidget(s.app(const ReaderScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Text and page'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Warm paper'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Larger text'));
      await tester.pumpAndSettle();

      expect(s.reader.prefs.paper, ReaderPaper.sepia);
      expect(s.reader.prefs.textStep, ReaderPrefs.defaultTextStep + 1);
      expect(
        find.byWidgetPredicate((Widget w) => w is ColoredBox && w.color == AppColors.sepia.bgPrimary),
        findsWidgets,
      );
    });
  });

  group('search', () {
    testWidgets('finds verses and opens the chapter at the verse', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      await s.reader.load();
      await tester.pumpWidget(s.app(const ReaderSearchScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(EditableText), 'jesus');
      await tester.pumpAndSettle();
      expect(find.text('1 verse found'), findsOneWidget);
      expect(find.text('John 2:3'), findsOneWidget);

      await tester.tap(find.text('John 2:3'));
      await tester.pumpAndSettle();
      expect((s.reader.book, s.reader.chapter), ('John', 2));
      expect(s.reader.takeFocusVerse(), 3);
    });

    testWidgets('no match says so, and nothing is shown before typing', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      await s.reader.load();
      await tester.pumpWidget(s.app(const ReaderSearchScreen()));
      await tester.pumpAndSettle();
      expect(find.text('No verses found'), findsNothing);
      await tester.enterText(find.byType(EditableText), 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text('No verses found'), findsOneWidget);
    });

    testWidgets('a long result list says it is showing the first 100', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      await s.reader.load();
      await tester.pumpWidget(s.app(const ReaderSearchScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'text');
      await tester.pumpAndSettle();
      expect(find.textContaining('Showing the first 100 of'), findsOneWidget);
    });
  });

  group('books and bookmarks', () {
    testWidgets('a book opens its chapters and a chapter opens in the reader', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      await s.reader.load();
      await tester.pumpWidget(s.app(const ReaderNavScreen()));
      await tester.pumpAndSettle();

      expect(find.text('OLD TESTAMENT'), findsOneWidget);
      await tester.tap(find.text('Genesis'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Genesis 2'));
      await tester.pumpAndSettle();
      expect((s.reader.book, s.reader.chapter), ('Gen', 2));
    });

    testWidgets('the Bookmarks tab lists marked verses and opens one', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      await s.reader.load();
      await tester.pumpWidget(s.app(const ReaderNavScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Bookmarks'));
      await tester.pumpAndSettle();
      expect(find.text('No bookmarks yet'), findsOneWidget);

      await s.bookmarks.toggleBookmark('en', john22);
      await tester.pumpAndSettle();
      expect(find.text('John 2:3'), findsOneWidget);
      await tester.tap(find.text('John 2:3'));
      await tester.pumpAndSettle();
      expect((s.reader.book, s.reader.chapter), ('John', 2));
      expect(s.reader.takeFocusVerse(), 3);
    });
  });

  group('settings', () {
    testWidgets('the reader row opens the reader; an installed pack can be removed', (WidgetTester tester) async {
      _size(tester);
      final TestScope s = await _installed();
      await tester.pumpWidget(s.app(const SettingsScreen()));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Remove the English Bible download'), 300);
      await tester.tap(find.text('Remove the English Bible download'));
      await tester.pumpAndSettle();
      expect(s.packStorage.bytes, isEmpty);
      expect(find.text('Remove the English Bible download'), findsNothing);

      await tester.scrollUntilVisible(find.text('Read the whole Bible in your language'), -300);
      await tester.tap(find.text('Read the whole Bible in your language'));
      await tester.pumpAndSettle();
      expect(s.pushed.last.$1, Routes.reader);
    });
  });
}
