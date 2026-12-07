import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ruach/app_scope.dart';
import 'package:ruach/core/logic/reader_index.dart';
import 'package:ruach/l10n/app_localizations.dart';
import 'package:ruach/screens/reader_theme.dart';
import 'package:ruach/screens/verse_block.dart';
import 'package:ruach/theme/app_icon.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/theme/icons.dart';
import 'package:ruach/theme/tokens.dart';
import 'package:ruach/widgets/app_row.dart';
import 'package:ruach/widgets/empty_state.dart';
import 'package:ruach/widgets/nav_bar.dart';

/// Search the Bible in the reading language. Every word typed must appear in
/// the verse; choosing a result opens its chapter at that verse.
class ReaderSearchScreen extends StatefulWidget {
  const ReaderSearchScreen({super.key});

  @override
  State<ReaderSearchScreen> createState() => _ReaderSearchScreenState();
}

class _ReaderSearchScreenState extends State<ReaderSearchScreen> {
  static const int _limit = 100;

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();
  SearchResult _result = SearchResult.empty;
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String text) {
    final ReaderIndex? index = AppScope.of(context).reader.index;
    setState(() {
      _query = text.trim();
      _result = index == null ? SearchResult.empty : index.search(text, limit: _limit);
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    return ReaderThemed(
      child: Builder(
        builder: (BuildContext context) {
          final AppThemeData theme = AppTheme.of(context);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              NavBar(
                title: l.readerSearch,
                onBack: () => Navigator.of(context).maybePop(),
                backLabel: l.commonBack,
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colors.bgTertiary,
                    borderRadius: BorderRadius.circular(AppRadii.button),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: AppHit.min),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
                      child: Row(
                        children: <Widget>[
                          AppIcon(AppIcons.search, size: AppIconSizes.rowLeading, color: theme.colors.textTertiary),
                          const SizedBox(width: AppSpacing.s8),
                          Expanded(
                            child: Semantics(
                              textField: true,
                              label: l.readerSearchHint,
                              child: Stack(
                                alignment: AlignmentDirectional.centerStart,
                                children: <Widget>[
                                  ListenableBuilder(
                                    listenable: _controller,
                                    builder: (BuildContext context, Widget? _) => _controller.text.isEmpty
                                        ? ExcludeSemantics(
                                            child: Text(
                                              l.readerSearchHint,
                                              style: theme.type.body.copyWith(color: theme.colors.textTertiary),
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                  EditableText(
                                    controller: _controller,
                                    focusNode: _focus,
                                    autofocus: true,
                                    style: theme.type.body,
                                    cursorColor: theme.colors.accent,
                                    backgroundCursorColor: theme.colors.bgTertiary,
                                    textInputAction: TextInputAction.search,
                                    onChanged: _changed,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: _results(context, l, theme)),
            ],
          );
        },
      ),
    );
  }

  Widget _results(BuildContext context, AppLocalizations l, AppThemeData theme) {
    if (_query.isEmpty) return const SizedBox.shrink();
    if (_result.total == 0) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.s32),
        child: EmptyState(icon: AppIcons.search, title: l.readerSearchEmpty),
      );
    }
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: AppSpacing.s32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s8),
            child: Text(
              _result.total > _result.hits.length
                  ? l.readerSearchShowing(_result.hits.length, _result.total)
                  : l.readerSearchCount(_result.total),
              style: theme.type.footnote,
            ),
          ),
          for (final SearchHit hit in _result.hits)
            AppRow(
              label: VerseText.reference(l, hit.ref),
              subtitle: hit.text,
              onTap: () {
                AppScope.of(context).reader.open(hit.ref.book, hit.ref.chapter, verse: hit.ref.verse);
                Navigator.of(context).maybePop();
              },
            ),
        ],
      ),
    );
  }
}
