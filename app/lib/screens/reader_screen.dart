import 'package:flutter/widgets.dart';
import 'package:ruach/app_scope.dart';
import 'package:ruach/core/logic/locale_rules.dart';
import 'package:ruach/core/models/bible_pack.dart';
import 'package:ruach/core/models/reader_prefs.dart';
import 'package:ruach/core/models/verse.dart';
import 'package:ruach/l10n/app_localizations.dart';
import 'package:ruach/l10n/names.dart';
import 'package:ruach/providers/bookmark_provider.dart';
import 'package:ruach/providers/reader_provider.dart';
import 'package:ruach/screens/pack_prompt.dart';
import 'package:ruach/screens/reader_theme.dart';
import 'package:ruach/screens/routes.dart';
import 'package:ruach/screens/verse_block.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/theme/icons.dart';
import 'package:ruach/theme/tokens.dart';
import 'package:ruach/widgets/app_chip.dart';
import 'package:ruach/widgets/app_segmented.dart';
import 'package:ruach/widgets/nav_bar.dart';
import 'package:ruach/widgets/pressable.dart';

/// The Bible reader: one chapter at a time in the reading language, with
/// bookmarks, four highlight colours, text size, and white, dark or warm
/// paper. It never shows ads. Until the language's pack is downloaded it
/// shows the download prompt instead.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, this.onShare});

  final ShareText? onShare;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final ScrollController _scroll = ScrollController();
  final Map<int, GlobalKey> _keys = <int, GlobalKey>{};
  int? _selected;
  bool _display = false;
  String? _shown;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final ReaderProvider reader = AppScope.of(context).reader;
    if (!reader.loaded) reader.load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  GlobalKey _key(int verse) => _keys.putIfAbsent(verse, () => GlobalKey());

  /// Called on every build: when the chapter changed, start at the top (or at
  /// the verse the player came for) and clear the selection.
  void _syncPosition(ReaderProvider reader) {
    final String here = '${reader.language}|${reader.book}|${reader.chapter}';
    final int? focus = reader.takeFocusVerse();
    if (here == _shown && focus == null) return;
    _shown = here;
    _selected = focus;
    _keys.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (focus != null) {
        final BuildContext? target = _keys[focus]?.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(target, alignment: 0.15);
          return;
        }
      }
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  void _open(String route) => Navigator.of(context).pushNamed(route);

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final ReaderProvider reader = scope.reader;
    final AppLocalizations l = AppLocalizations.of(context);
    return ReaderThemed(
      child: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[reader, scope.progress]),
        builder: (BuildContext context, Widget? _) {
          final BiblePack? pack = reader.pack;
          if (reader.loaded && pack != null) _syncPosition(reader);
          final AppThemeData theme = AppTheme.of(context);
          final bool ready = reader.loaded && pack != null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              NavBar(
                title: ready
                    ? l.readerChapterTitle(bookName(l, reader.book), reader.chapter)
                    : l.readerTitle,
                onBack: () => Navigator.of(context).maybePop(),
                backLabel: l.commonBack,
                actions: ready
                    ? <Widget>[
                        AppChip(
                          label: '', // l10n-ok: icon-only chip, spoken label is semanticLabel
                          icon: AppIcons.search,
                          semanticLabel: l.readerSearch,
                          onTap: () => _open(Routes.readerSearch),
                        ),
                        AppChip(
                          label: '', // l10n-ok: icon-only chip, spoken label is semanticLabel
                          icon: AppIcons.bookList,
                          semanticLabel: l.readerBooks,
                          onTap: () => _open(Routes.readerNav),
                        ),
                        AppChip(
                          label: '', // l10n-ok: icon-only chip, spoken label is semanticLabel
                          icon: AppIcons.textSize,
                          semanticLabel: l.readerTextSettings,
                          tone: _display ? ChipTone.accent : ChipTone.neutral,
                          onTap: () => setState(() => _display = !_display),
                        ),
                      ]
                    : const <Widget>[],
              ),
              if (!reader.loaded)
                Expanded(
                  child: Center(child: Text(l.readerLoading, style: theme.type.body)),
                )
              else if (pack == null)
                const Expanded(child: PackPrompt())
              else ...<Widget>[
                if (_display) _DisplayPanel(reader: reader),
                Expanded(child: _chapter(context, scope, pack, l, theme)),
                if (_selected != null) _verseActions(context, scope, pack, l, theme),
                _ChapterBar(reader: reader),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _chapter(
    BuildContext context,
    AppScope scope,
    BiblePack pack,
    AppLocalizations l,
    AppThemeData theme,
  ) {
    final ReaderProvider reader = scope.reader;
    final List<String> verses = pack.chapter(reader.book, reader.chapter) ?? const <String>[];
    final TextDirection direction =
        LocaleRules.isRtl(pack.language) ? TextDirection.rtl : TextDirection.ltr;
    final double size = 17 * reader.prefs.textScale;
    final TextStyle body = theme.type.body.copyWith(fontSize: size, height: 1.65);
    if (pack.isMissing(reader.book, reader.chapter)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s24),
          child: Text(l.readerChapterMissing, textAlign: TextAlign.center, style: theme.type.body),
        ),
      );
    }
    return Directionality(
      textDirection: direction,
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s16,
          AppSpacing.s16,
          AppSpacing.s16,
          AppSpacing.s32,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < verses.length; i++)
              if (verses[i].isNotEmpty)
                _verse(scope, pack.language, i + 1, verses[i], body, theme),
          ],
        ),
      ),
    );
  }

  Widget _verse(
    AppScope scope,
    String language,
    int number,
    String text,
    TextStyle body,
    AppThemeData theme,
  ) {
    final ReaderProvider reader = scope.reader;
    final VerseRef ref = VerseRef(book: reader.book, chapter: reader.chapter, verse: number);
    final int? colour = scope.bookmarks.highlightOf(language, ref);
    final bool marked = scope.bookmarks.isBookmarked(language, ref);
    final bool selected = _selected == number;
    final Color? fill = colour == null ? null : theme.colors.highlights[colour];
    return Semantics(
      key: _key(number),
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selected = selected ? null : number),
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.s4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill ?? (selected ? theme.colors.bgTertiary : null),
              borderRadius: BorderRadius.circular(AppRadii.chip),
              border: selected ? Border.all(color: theme.colors.accent, width: AppStroke.focus) : null,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s4),
              child: Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    TextSpan(
                      text: '$number ', // l10n-ok: verse number
                      style: body.copyWith(
                        fontSize: body.fontSize! * 0.65,
                        fontWeight: FontWeight.w700,
                        color: colour == null ? theme.colors.accent : theme.colors.textPrimary,
                      ),
                    ),
                    TextSpan(text: text),
                    if (marked)
                      TextSpan(
                        text: ' ●', // l10n-ok: bookmark dot
                        style: body.copyWith(fontSize: body.fontSize! * 0.6, color: theme.colors.accent),
                      ),
                  ],
                ),
                style: body,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _verseActions(
    BuildContext context,
    AppScope scope,
    BiblePack pack,
    AppLocalizations l,
    AppThemeData theme,
  ) {
    final ReaderProvider reader = scope.reader;
    final int number = _selected!;
    final VerseRef ref = VerseRef(book: reader.book, chapter: reader.chapter, verse: number);
    final bool marked = scope.bookmarks.isBookmarked(pack.language, ref);
    final int? colour = scope.bookmarks.highlightOf(pack.language, ref);
    final String text = pack.verse(reader.book, reader.chapter, number) ?? '';
    final String reference = VerseText.reference(l, ref);
    final ShareText? share = widget.onShare;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colors.bgSecondary,
        border: Border(top: BorderSide(color: theme.colors.border, width: AppStroke.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // The four colours always share one row, even on a narrow phone.
            Row(
              children: <Widget>[
                for (int i = 0; i < highlightColorCount; i++)
                  _Swatch(
                    color: theme.colors.highlights[i],
                    active: colour == i,
                    label: _highlightLabel(l, i),
                    onTap: () => scope.bookmarks.toggleHighlight(pack.language, ref, i),
                  ),
              ],
            ),
            Wrap(
              spacing: AppSpacing.s8,
              runSpacing: AppSpacing.s8,
              children: <Widget>[
                AppChip(
                  label: marked ? l.readerBookmarkRemove : l.readerBookmarkAdd,
                  icon: AppIcons.bookmark,
                  tone: marked ? ChipTone.accent : ChipTone.neutral,
                  onTap: () => scope.bookmarks.toggleBookmark(pack.language, ref),
                ),
                if (share != null)
                  AppChip(
                    label: l.verseShare,
                    icon: AppIcons.share,
                    onTap: () => share(l.verseShareText(text, reference)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _highlightLabel(AppLocalizations l, int index) => switch (index) {
      0 => l.readerHighlightYellow,
      1 => l.readerHighlightGreen,
      2 => l.readerHighlightBlue,
      _ => l.readerHighlightPink,
    };

/// A round colour choice for highlighting; the visible dot is smaller than
/// the 48 square hit area.
class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.active,
    required this.label,
    required this.onTap,
  });

  final Color color;
  final bool active;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    return Semantics(
      selected: active,
      child: Pressable(
        onTap: onTap,
        semanticLabel: label,
        builder: (BuildContext context, bool pressed) => SizedBox(
          width: AppHit.min,
          height: AppHit.min,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: active ? theme.colors.accent : theme.colors.border,
                  width: active ? AppStroke.focus : AppStroke.hairline,
                ),
              ),
              child: const SizedBox(width: 28, height: 28),
            ),
          ),
        ),
      ),
    );
  }
}

/// Text size and page colour, opened from the nav bar.
class _DisplayPanel extends StatelessWidget {
  const _DisplayPanel({required this.reader});

  final ReaderProvider reader;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppThemeData theme = AppTheme.of(context);
    final ReaderPrefs prefs = reader.prefs;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colors.bgSecondary,
        border: Border(
          bottom: BorderSide(color: theme.colors.border, width: AppStroke.hairline),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            AppSegmented<ReaderPaper>(
              options: <SegmentOption<ReaderPaper>>[
                SegmentOption<ReaderPaper>(value: ReaderPaper.light, label: l.readerPaperLight),
                SegmentOption<ReaderPaper>(value: ReaderPaper.sepia, label: l.readerPaperSepia),
                SegmentOption<ReaderPaper>(value: ReaderPaper.dark, label: l.readerPaperDark),
              ],
              selected: prefs.paper,
              onChanged: reader.setPaper,
            ),
            const SizedBox(height: AppSpacing.s8),
            Wrap(
              spacing: AppSpacing.s8,
              runSpacing: AppSpacing.s8,
              children: <Widget>[
                AppChip(
                  label: l.readerTextSmaller,
                  onTap: prefs.textStep > 0 ? () => reader.setTextStep(prefs.textStep - 1) : null,
                ),
                AppChip(
                  label: l.readerTextLarger,
                  onTap: prefs.textStep < ReaderPrefs.maxTextStep
                      ? () => reader.setTextStep(prefs.textStep + 1)
                      : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Previous and next chapter, pinned under the text.
class _ChapterBar extends StatelessWidget {
  const _ChapterBar({required this.reader});

  final ReaderProvider reader;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppThemeData theme = AppTheme.of(context);
    final double bottom = MediaQuery.paddingOf(context).bottom;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colors.bgPrimary,
        border: Border(top: BorderSide(color: theme.colors.border, width: AppStroke.hairline)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s8, AppSpacing.s16, AppSpacing.s8 + bottom),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            AppChip(
              label: l.readerPrevious,
              icon: AppIcons.back,
              onTap: reader.hasPrevious ? reader.previousChapter : null,
            ),
            AppChip(
              label: l.readerNext,
              icon: AppIcons.forward,
              onTap: reader.hasNext ? reader.nextChapter : null,
            ),
          ],
        ),
      ),
    );
  }
}
