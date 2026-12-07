import 'package:ruach/core/models/bible_books.dart';
import 'package:ruach/core/models/json_read.dart';

/// One language's full Bible, read from a downloaded pack (format in
/// tools/scripture/pack.py). A chapter is a list of verse texts indexed by
/// verse number minus one; an empty text is a verse number the translation
/// does not have, and an empty chapter is a chapter missing from the source.
final class BiblePack {
  BiblePack._(this.language, this.name, this._books, this.missing);

  /// Reads decoded pack JSON. Returns null when it is not a usable pack
  /// (wrong schema, wrong shape, or not all 66 books); it never throws.
  static BiblePack? tryParse(Object? json) {
    final Map<String, Object?> root = asJsonMap(json);
    if (readInt(root['schema'], 0) != 1) return null;
    final String language = readString(root['language'], '');
    if (language.isEmpty) return null;
    final Map<String, Object?> rawBooks = asJsonMap(root['books']);
    final Map<String, List<List<String>>> books = <String, List<List<String>>>{};
    for (final String id in BibleBooks.ids) {
      final Object? raw = rawBooks[id];
      if (raw is! List<Object?> || raw.isEmpty) return null;
      final List<List<String>> chapters = <List<String>>[];
      for (final Object? chapter in raw) {
        if (chapter is! List<Object?>) return null;
        final List<String> verses = <String>[];
        for (final Object? verse in chapter) {
          if (verse is! String) return null;
          verses.add(verse);
        }
        chapters.add(List<String>.unmodifiable(verses));
      }
      books[id] = List<List<String>>.unmodifiable(chapters);
    }
    return BiblePack._(
      language,
      readString(root['name'], language),
      books,
      readStringSet(root['missing']),
    );
  }

  final String language;
  final String name;
  final Map<String, List<List<String>>> _books;

  /// Chapters the source translation lacks, as `Book.chapter` (Hindi has
  /// `1Kgs.18`).
  final Set<String> missing;

  int chapterCount(String book) => _books[book]?.length ?? 0;

  /// The verse texts of a chapter (empty strings are absent verse numbers),
  /// or null for a chapter outside the book.
  List<String>? chapter(String book, int chapter) {
    final List<List<String>>? chapters = _books[book];
    if (chapters == null || chapter < 1 || chapter > chapters.length) return null;
    return chapters[chapter - 1];
  }

  /// True when the chapter exists in the book but the source has no text.
  bool isMissing(String book, int chapter) =>
      missing.contains('$book.$chapter') ||
      (this.chapter(book, chapter)?.isEmpty ?? false);

  /// The text of one verse, or null when it is absent.
  String? verse(String book, int chapter, int verse) {
    final List<String>? verses = this.chapter(book, chapter);
    if (verses == null || verse < 1 || verse > verses.length) return null;
    final String text = verses[verse - 1];
    return text.isEmpty ? null : text;
  }
}
