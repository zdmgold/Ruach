import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:ruach/core/logic/pack_installer.dart';
import 'package:ruach/core/logic/reader_index.dart';
import 'package:ruach/core/models/bible_books.dart';
import 'package:ruach/core/models/bible_pack.dart';
import 'package:ruach/core/models/pack_manifest.dart';
import 'package:ruach/core/models/reader_prefs.dart';
import 'package:ruach/core/models/verse.dart';
import 'package:ruach/core/ports/file_store.dart';
import 'package:ruach/core/ports/pack_storage.dart';
import 'package:ruach/providers/flags_provider.dart';

/// The Bible reader's state: which packs are installed, the open pack and its
/// search index, the reading position, and the reader's own preferences.
/// Nothing is fetched until [download] is called after the player agreed.
final class ReaderProvider extends ChangeNotifier {
  ReaderProvider({
    required this._installer,
    required this._storage,
    required this._store,
    required this._flags,
    required this._appLanguage,
    this.onError,
  });

  static const String storageKey = 'reader';

  final PackInstaller _installer;
  final PackStorage _storage;
  final KeyValueStore _store;
  final FlagsProvider _flags;
  final String Function() _appLanguage;
  final void Function(String message)? onError;

  ReaderPrefs _prefs = const ReaderPrefs();
  Set<String> _installed = const <String>{};
  BiblePack? _pack;
  ReaderIndex? _index;
  PackManifest? _manifest;
  Future<PackEntry?>? _entry;
  String? _entryFor;
  bool _downloading = false;
  PackInstallResult? _lastResult;
  int? _focusVerse;
  bool _loaded = false;
  Future<void> _tail = Future<void>.value();

  ReaderPrefs get prefs => _prefs;
  Set<String> get installed => _installed;
  BiblePack? get pack => _pack;
  ReaderIndex? get index => _index;
  bool get downloading => _downloading;

  /// The result of the last [download], or null before one (cleared when a
  /// new download starts).
  PackInstallResult? get lastResult => _lastResult;

  /// The reader language: the saved one, else the app language.
  String get language => _prefs.language ?? _appLanguage();

  /// True when the player has no pack for [language] yet.
  bool get needsPack => _pack == null;

  /// False when the remote switch has turned downloads off.
  bool get downloadAllowed => _flags.value.readerDownloadEnabled;

  String get book => _prefs.book;
  int get chapter => _prefs.chapter;

  /// The verse to scroll to after opening from a verse card, consumed once.
  int? takeFocusVerse() {
    final int? v = _focusVerse;
    _focusVerse = null;
    return v;
  }

  /// Reads saved preferences and finds installed packs. Never throws.
  Future<void> load() async {
    try {
      final String? text = await _store.getString(storageKey);
      if (text != null) _prefs = ReaderPrefs.fromJson(jsonDecode(text));
    } on Object catch (e) {
      onError?.call('reader settings could not be read: $e');
    }
    await _refreshInstalled();
    await _openPack();
    _loaded = true;
    notifyListeners();
  }

  /// Opens the reader on [language] (the player's choice in the reader).
  Future<void> setLanguage(String language) async {
    _prefs = _prefs.copyWith(language: language);
    _lastResult = null;
    _manifest = null;
    _entry = null;
    await _openPack();
    _save();
    notifyListeners();
  }

  /// The manifest entry for the reader language (size for the prompt), or
  /// null when it cannot be fetched. Only called to show the download prompt.
  Future<PackEntry?> entry() {
    if (_entry == null || _entryFor != language) {
      _entryFor = language;
      _entry = _fetchEntry();
    }
    return _entry!;
  }

  Future<PackEntry?> _fetchEntry() async {
    _manifest ??= await _installer.manifest();
    return _manifest?.entryFor(language);
  }

  /// Downloads and installs the pack for the reader language.
  Future<PackInstallResult> download() async {
    if (_downloading) return PackInstallResult.offline;
    if (!downloadAllowed) {
      _lastResult = PackInstallResult.unavailable;
      notifyListeners();
      return PackInstallResult.unavailable;
    }
    _downloading = true;
    _lastResult = null;
    notifyListeners();
    final String target = language;
    final PackInstallResult result = await _installer.install(target);
    _downloading = false;
    _lastResult = result;
    if (result != PackInstallResult.installed) {
      // The next look at the size asks the site again.
      _manifest = null;
      _entry = null;
    }
    if (result == PackInstallResult.installed) {
      await _refreshInstalled();
      if (target == language) await _openPack();
    }
    notifyListeners();
    return result;
  }

  /// Deletes an installed pack (Settings).
  Future<void> deletePack(String language) async {
    try {
      await _storage.delete(language);
    } on Object catch (e) {
      onError?.call('pack could not be deleted: $e');
    }
    await _refreshInstalled();
    if (language == this.language) {
      _pack = null;
      _index = null;
    }
    notifyListeners();
  }

  /// Moves to a chapter, clamped to the open pack.
  void open(String book, int chapter, {int? verse}) {
    final String b = BibleBooks.isKnown(book) ? book : 'John';
    final int count = _pack?.chapterCount(b) ?? 0;
    final int c = count == 0 ? chapter.clamp(1, 150) : chapter.clamp(1, count);
    _focusVerse = verse;
    _prefs = _prefs.copyWith(book: b, chapter: c);
    _save();
    notifyListeners();
  }

  /// Opens the chapter of a verse card's reference.
  void openRef(VerseRef ref) => open(ref.book, ref.chapter, verse: ref.verse);

  bool get hasNext => _neighbour(1) != null;
  bool get hasPrevious => _neighbour(-1) != null;

  void nextChapter() {
    final (String, int)? n = _neighbour(1);
    if (n != null) open(n.$1, n.$2);
  }

  void previousChapter() {
    final (String, int)? n = _neighbour(-1);
    if (n != null) open(n.$1, n.$2);
  }

  (String, int)? _neighbour(int step) {
    final BiblePack? pack = _pack;
    if (pack == null) return null;
    final int count = pack.chapterCount(book);
    final int target = chapter + step;
    if (target >= 1 && target <= count) return (book, target);
    final String? other = step > 0 ? BibleBooks.next(book) : BibleBooks.previous(book);
    if (other == null) return null;
    return (other, step > 0 ? 1 : pack.chapterCount(other));
  }

  void setTextStep(int step) {
    _prefs = _prefs.copyWith(textStep: step);
    _save();
    notifyListeners();
  }

  void setPaper(ReaderPaper paper) {
    _prefs = _prefs.copyWith(paper: paper);
    _save();
    notifyListeners();
  }

  /// Completes when every earlier save has finished.
  Future<void> flush() => _tail;

  bool get loaded => _loaded;

  /// Re-lists the installed packs (Settings shows them).
  Future<void> refreshInstalled() async {
    await _refreshInstalled();
    notifyListeners();
  }

  Future<void> _refreshInstalled() async {
    try {
      _installed = await _storage.installed();
    } on Object catch (e) {
      _installed = const <String>{};
      onError?.call('packs could not be listed: $e');
    }
  }

  Future<void> _openPack() async {
    _pack = null;
    _index = null;
    final String target = language;
    if (!_installed.contains(target)) return;
    try {
      final BiblePack? pack = BiblePack.tryParse(await _storage.load(target));
      if (pack == null) {
        // A damaged pack is removed so the player is offered the download again.
        await _storage.delete(target);
        await _refreshInstalled();
        return;
      }
      _pack = pack;
      _index = ReaderIndex(pack);
    } on Object catch (e) {
      onError?.call('pack could not be opened: $e');
    }
  }

  void _save() {
    final String text = jsonEncode(_prefs.toJson());
    _tail = _tail.then((_) async {
      try {
        await _store.setString(storageKey, text);
      } on Object catch (e) {
        onError?.call('reader settings could not be saved: $e');
      }
    });
  }
}
