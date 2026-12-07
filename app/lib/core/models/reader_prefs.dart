import 'package:ruach/core/models/bible_books.dart';
import 'package:ruach/core/models/json_read.dart';

/// The reader's page colours: white, dark, or warm paper.
enum ReaderPaper { light, dark, sepia }

/// What the reader remembers between visits: its language (separate from the
/// app language), text size step, paper, and where the player stopped.
final class ReaderPrefs {
  const ReaderPrefs({
    this.language,
    this.textStep = defaultTextStep,
    this.paper = ReaderPaper.light,
    this.book = 'John',
    this.chapter = 1,
  });

  static const int defaultTextStep = 2;
  static const int maxTextStep = 4;

  /// Text scale for each step, applied to the body size (17).
  static const List<double> textScales = <double>[0.85, 1.0, 1.15, 1.35, 1.6];

  factory ReaderPrefs.fromJson(Object? json) {
    final Map<String, Object?> m = asJsonMap(json);
    final String? book = readStringOrNull(m['book']);
    final String? paper = readStringOrNull(m['paper']);
    final String? language = readStringOrNull(m['language']);
    return ReaderPrefs(
      language: language == null || language.isEmpty ? null : language,
      textStep: readInt(m['textStep'], defaultTextStep).clamp(0, maxTextStep),
      paper: ReaderPaper.values.firstWhere(
        (ReaderPaper p) => p.name == paper,
        orElse: () => ReaderPaper.light,
      ),
      book: book != null && BibleBooks.isKnown(book) ? book : 'John',
      chapter: readInt(m['chapter'], 1).clamp(1, 150),
    );
  }

  /// The reader language, or null until the player first opens the reader.
  final String? language;
  final int textStep;
  final ReaderPaper paper;
  final String book;
  final int chapter;

  double get textScale => textScales[textStep];

  ReaderPrefs copyWith({
    String? language,
    int? textStep,
    ReaderPaper? paper,
    String? book,
    int? chapter,
  }) =>
      ReaderPrefs(
        language: language ?? this.language,
        textStep: (textStep ?? this.textStep).clamp(0, maxTextStep),
        paper: paper ?? this.paper,
        book: book ?? this.book,
        chapter: chapter ?? this.chapter,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'language': language,
        'textStep': textStep,
        'paper': paper.name,
        'book': book,
        'chapter': chapter,
      };

  @override
  bool operator ==(Object other) =>
      other is ReaderPrefs &&
      other.language == language &&
      other.textStep == textStep &&
      other.paper == paper &&
      other.book == book &&
      other.chapter == chapter;

  @override
  int get hashCode => Object.hash(language, textStep, paper, book, chapter);
}
