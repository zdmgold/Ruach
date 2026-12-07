import 'package:ruach/core/models/bible_books.dart';
import 'package:ruach/core/models/progress.dart';
import 'package:ruach/core/models/verse.dart';
import 'package:ruach/providers/progress_provider.dart';

/// Bookmarks and highlights, kept in the progress file. Keys carry the reader
/// language (`en:John.3.16`) because translations number a few chapters
/// differently, so a mark belongs to the text it was made on.
abstract final class MarkKey {
  static String of(String language, VerseRef ref) => '$language:${ref.key}';

  /// The reference part, or null when [key] is not for [language].
  static VerseRef? refIn(String language, String key) {
    final String prefix = '$language:';
    if (!key.startsWith(prefix)) return null;
    return VerseRef.tryParse(key.substring(prefix.length));
  }
}

/// Number of highlight colours the reader offers (indices 0 to 3).
const int highlightColorCount = 4;

final class BookmarkProvider {
  BookmarkProvider(this._progress);

  final ProgressProvider _progress;

  bool isBookmarked(String language, VerseRef ref) =>
      _progress.value.bookmarks.contains(MarkKey.of(language, ref));

  /// The highlight colour index of a verse, or null when not highlighted.
  int? highlightOf(String language, VerseRef ref) =>
      _progress.value.highlights[MarkKey.of(language, ref)];

  Future<void> toggleBookmark(String language, VerseRef ref) {
    final String key = MarkKey.of(language, ref);
    return _progress.change((Progress p) {
      final Set<String> next = <String>{...p.bookmarks};
      if (!next.remove(key)) next.add(key);
      return p.copyWith(bookmarks: next);
    });
  }

  /// Highlights a verse with colour [index], or clears it when [index] is null
  /// or already the verse's colour.
  Future<void> toggleHighlight(String language, VerseRef ref, int index) {
    final String key = MarkKey.of(language, ref);
    final int safe = index.clamp(0, highlightColorCount - 1);
    return _progress.change((Progress p) {
      final Map<String, int> next = <String, int>{...p.highlights};
      if (next[key] == safe) {
        next.remove(key);
      } else {
        next[key] = safe;
      }
      return p.copyWith(highlights: next);
    });
  }

  /// Bookmarked verses in [language], in Bible order.
  List<VerseRef> bookmarks(String language) {
    final List<VerseRef> refs = <VerseRef>[
      for (final String key in _progress.value.bookmarks)
        if (MarkKey.refIn(language, key) case final VerseRef r) r,
    ];
    refs.sort(_byBible);
    return refs;
  }

  static int _byBible(VerseRef a, VerseRef b) {
    final int book = BibleBooks.ids.indexOf(a.book).compareTo(BibleBooks.ids.indexOf(b.book));
    if (book != 0) return book;
    final int chapter = a.chapter.compareTo(b.chapter);
    return chapter != 0 ? chapter : a.verse.compareTo(b.verse);
  }
}
