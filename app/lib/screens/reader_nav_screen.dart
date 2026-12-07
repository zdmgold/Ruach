import 'package:flutter/widgets.dart';
import 'package:ruach/app_scope.dart';
import 'package:ruach/core/models/bible_books.dart';
import 'package:ruach/core/models/bible_pack.dart';
import 'package:ruach/core/models/verse.dart';
import 'package:ruach/l10n/app_localizations.dart';
import 'package:ruach/l10n/names.dart';
import 'package:ruach/providers/reader_provider.dart';
import 'package:ruach/screens/reader_theme.dart';
import 'package:ruach/screens/verse_block.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/theme/icons.dart';
import 'package:ruach/theme/tokens.dart';
import 'package:ruach/widgets/app_chip.dart';
import 'package:ruach/widgets/app_row.dart';
import 'package:ruach/widgets/app_segmented.dart';
import 'package:ruach/widgets/empty_state.dart';
import 'package:ruach/widgets/nav_bar.dart';
import 'package:ruach/widgets/section_header.dart';

enum _Tab { books, bookmarks }

/// Pick a book and chapter, or jump to a bookmark. Choosing one opens it in
/// the reader and returns there.
class ReaderNavScreen extends StatefulWidget {
  const ReaderNavScreen({super.key});

  @override
  State<ReaderNavScreen> createState() => _ReaderNavScreenState();
}

class _ReaderNavScreenState extends State<ReaderNavScreen> {
  _Tab _tab = _Tab.books;
  String? _expanded;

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
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              NavBar(
                title: l.readerBooks,
                onBack: () => Navigator.of(context).maybePop(),
                backLabel: l.commonBack,
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: AppSegmented<_Tab>(
                  options: <SegmentOption<_Tab>>[
                    SegmentOption<_Tab>(value: _Tab.books, label: l.readerBooks),
                    SegmentOption<_Tab>(value: _Tab.bookmarks, label: l.readerBookmarks),
                  ],
                  selected: _tab,
                  onChanged: (_Tab t) => setState(() => _tab = t),
                ),
              ),
              Expanded(
                child: pack == null
                    ? const SizedBox.shrink()
                    : SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: AppSpacing.s32),
                        child: _tab == _Tab.books
                            ? _books(context, reader, pack, l)
                            : _bookmarks(context, scope, pack, l),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _go(String book, int chapter, {int? verse}) {
    AppScope.of(context).reader.open(book, chapter, verse: verse);
    Navigator.of(context).maybePop();
  }

  Widget _books(BuildContext context, ReaderProvider reader, BiblePack pack, AppLocalizations l) {
    final AppThemeData theme = AppTheme.of(context);
    final List<Widget> rows = <Widget>[];
    for (final String book in BibleBooks.ids) {
      if (book == 'Gen') rows.add(SectionHeader(l.readerOldTestament));
      if (book == 'Matt') rows.add(SectionHeader(l.readerNewTestament));
      final bool open = _expanded == book;
      rows.add(
        AppRow(
          label: bookName(l, book),
          trailing: Text(
            '${pack.chapterCount(book)}',
            style: theme.type.footnote.copyWith(
              color: book == reader.book ? theme.colors.accent : theme.colors.textTertiary,
            ),
          ),
          onTap: () => setState(() => _expanded = open ? null : book),
        ),
      );
      if (open) {
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              AppSpacing.s4,
              AppSpacing.s16,
              AppSpacing.s8,
            ),
            child: Wrap(
              spacing: AppSpacing.s8,
              runSpacing: AppSpacing.s8,
              children: <Widget>[
                for (int c = 1; c <= pack.chapterCount(book); c++)
                  AppChip(
                    label: '$c', // l10n-ok: chapter number
                    semanticLabel: l.readerChapterTitle(bookName(l, book), c),
                    tone: book == reader.book && c == reader.chapter
                        ? ChipTone.accent
                        : ChipTone.neutral,
                    onTap: () => _go(book, c),
                  ),
              ],
            ),
          ),
        );
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }

  Widget _bookmarks(BuildContext context, AppScope scope, BiblePack pack, AppLocalizations l) {
    final List<VerseRef> refs = scope.bookmarks.bookmarks(pack.language);
    if (refs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.s32),
        child: EmptyState(
          icon: AppIcons.bookmark,
          title: l.readerNoBookmarks,
          subtitle: l.readerNoBookmarksBody,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final VerseRef ref in refs)
          AppRow(
            icon: AppIcons.bookmark,
            label: VerseText.reference(l, ref),
            subtitle: pack.verse(ref.book, ref.chapter, ref.verse),
            onTap: () => _go(ref.book, ref.chapter, verse: ref.verse),
          ),
      ],
    );
  }
}
