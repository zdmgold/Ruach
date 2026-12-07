import 'package:ruach/core/models/bible_books.dart';
import 'package:ruach/core/models/bible_pack.dart';
import 'package:ruach/core/models/verse.dart';

/// One search result.
final class SearchHit {
  const SearchHit(this.ref, this.text);

  final VerseRef ref;
  final String text;
}

/// A search outcome: the first [hits] in Bible order and how many verses
/// matched in all.
final class SearchResult {
  const SearchResult(this.hits, this.total);

  static const SearchResult empty = SearchResult(<SearchHit>[], 0);

  final List<SearchHit> hits;
  final int total;
}

/// Full-text search over one pack. Every word of the query must appear in the
/// verse (any order); case, Latin accents and Hebrew and Arabic vowel marks
/// are ignored. The folded text is built once, on first use.
final class ReaderIndex {
  ReaderIndex(this.pack);

  final BiblePack pack;

  late final List<_Entry> _entries = _build();

  List<_Entry> _build() {
    final List<_Entry> entries = <_Entry>[];
    for (final String book in BibleBooks.ids) {
      for (int c = 1; c <= pack.chapterCount(book); c++) {
        final List<String> verses = pack.chapter(book, c)!;
        for (int v = 1; v <= verses.length; v++) {
          final String text = verses[v - 1];
          if (text.isEmpty) continue;
          entries.add(_Entry(book, c, v, text, fold(text)));
        }
      }
    }
    return entries;
  }

  /// Searches the whole Bible, or only [books] when given.
  SearchResult search(String query, {int limit = 100, Set<String>? books}) {
    final List<String> terms = fold(query)
        .split(' ')
        .where((String t) => t.isNotEmpty)
        .toList();
    if (terms.isEmpty) return SearchResult.empty;
    final List<SearchHit> hits = <SearchHit>[];
    int total = 0;
    for (final _Entry e in _entries) {
      if (books != null && !books.contains(e.book)) continue;
      bool all = true;
      for (final String t in terms) {
        if (!e.folded.contains(t)) {
          all = false;
          break;
        }
      }
      if (!all) continue;
      total++;
      if (hits.length < limit) {
        hits.add(SearchHit(VerseRef(book: e.book, chapter: e.chapter, verse: e.verse), e.text));
      }
    }
    return SearchResult(List<SearchHit>.unmodifiable(hits), total);
  }

  /// Lower-cases [text], drops Latin accents and the combining marks used in
  /// pointed Hebrew and vowelled Arabic, and collapses whitespace.
  static String fold(String text) {
    final StringBuffer out = StringBuffer();
    bool space = true;
    for (final int rune in text.toLowerCase().runes) {
      if (_isMark(rune)) continue;
      final int mapped = _latin[rune] ?? rune;
      if (mapped == 0x20 || mapped == 0xA0 || mapped == 0x09 || mapped == 0x0A) {
        if (!space) out.write(' ');
        space = true;
      } else {
        out.writeCharCode(mapped);
        space = false;
      }
    }
    return out.toString().trimRight();
  }

  static bool _isMark(int r) =>
      (r >= 0x0300 && r <= 0x036F) || // combining diacritics
      (r >= 0x0591 && r <= 0x05C7) || // Hebrew points and cantillation
      (r >= 0x064B && r <= 0x065F) || // Arabic vowel marks
      r == 0x0670 ||
      (r >= 0x06D6 && r <= 0x06ED);

  static final Map<int, int> _latin = _buildLatin();

  static Map<int, int> _buildLatin() {
    const Map<String, String> groups = <String, String>{
      'a': 'àáâãäåā', 'c': 'çćč', 'e': 'èéêëēě', 'i': 'ìíîïī', 'n': 'ñń',
      'o': 'òóôõöøō', 'u': 'ùúûüū', 'y': 'ýÿ', 's': 'śš', 'z': 'źżž',
    };
    final Map<int, int> map = <int, int>{};
    groups.forEach((String base, String variants) {
      for (final int r in variants.runes) {
        map[r] = base.codeUnitAt(0);
      }
    });
    return map;
  }
}

final class _Entry {
  const _Entry(this.book, this.chapter, this.verse, this.text, this.folded);

  final String book;
  final int chapter;
  final int verse;
  final String text;
  final String folded;
}
