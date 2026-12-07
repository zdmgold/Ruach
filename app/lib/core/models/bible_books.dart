/// The 66 books of the Protestant canon in reading order, by OSIS id. These
/// are the books every source translation contains (blueprint section 5).
abstract final class BibleBooks {
  static const List<String> ids = <String>[
    'Gen', 'Exod', 'Lev', 'Num', 'Deut', 'Josh', 'Judg', 'Ruth', '1Sam', '2Sam',
    '1Kgs', '2Kgs', '1Chr', '2Chr', 'Ezra', 'Neh', 'Esth', 'Job', 'Ps', 'Prov',
    'Eccl', 'Song', 'Isa', 'Jer', 'Lam', 'Ezek', 'Dan', 'Hos', 'Joel', 'Amos',
    'Obad', 'Jonah', 'Mic', 'Nah', 'Hab', 'Zeph', 'Hag', 'Zech', 'Mal', 'Matt',
    'Mark', 'Luke', 'John', 'Acts', 'Rom', '1Cor', '2Cor', 'Gal', 'Eph', 'Phil',
    'Col', '1Thess', '2Thess', '1Tim', '2Tim', 'Titus', 'Phlm', 'Heb', 'Jas',
    '1Pet', '2Pet', '1John', '2John', '3John', 'Jude', 'Rev',
  ];

  /// Matthew is the first book of the New Testament.
  static const int newTestamentStart = 39;

  static bool isKnown(String book) => ids.contains(book);

  static bool isNewTestament(String book) {
    final int i = ids.indexOf(book);
    return i >= newTestamentStart;
  }

  /// The book after [book], or null after Revelation or for an unknown id.
  static String? next(String book) {
    final int i = ids.indexOf(book);
    return i < 0 || i + 1 >= ids.length ? null : ids[i + 1];
  }

  /// The book before [book], or null before Genesis or for an unknown id.
  static String? previous(String book) {
    final int i = ids.indexOf(book);
    return i <= 0 ? null : ids[i - 1];
  }
}
