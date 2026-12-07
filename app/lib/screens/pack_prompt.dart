import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:ruach/app_scope.dart';
import 'package:ruach/core/logic/locale_rules.dart';
import 'package:ruach/core/logic/pack_installer.dart';
import 'package:ruach/core/models/pack_manifest.dart';
import 'package:ruach/l10n/app_localizations.dart';
import 'package:ruach/l10n/language_names.dart';
import 'package:ruach/providers/reader_provider.dart';
import 'package:ruach/theme/app_icon.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/theme/icons.dart';
import 'package:ruach/theme/tokens.dart';
import 'package:ruach/widgets/app_segmented.dart';
import 'package:ruach/widgets/primary_button.dart';
import 'package:ruach/widgets/section_header.dart';

/// Shown in the reader until the pack for the reading language is on the
/// device. Nothing is fetched until the player taps Download, and the game
/// never needs it. It shows the size, the result of the last try, and a retry.
class PackPrompt extends StatelessWidget {
  const PackPrompt({super.key});

  @override
  Widget build(BuildContext context) {
    final ReaderProvider reader = AppScope.of(context).reader;
    final AppLocalizations l = AppLocalizations.of(context);
    final AppThemeData theme = AppTheme.of(context);
    return ListenableBuilder(
      listenable: reader,
      builder: (BuildContext context, Widget? _) {
        final String language = reader.language;
        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: AppSpacing.s32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: AppSpacing.s32),
              Center(child: AppIcon(AppIcons.verse, size: AppIconSizes.hero, color: theme.colors.accent)),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.s24,
                  AppSpacing.s16,
                  AppSpacing.s24,
                  AppSpacing.s8,
                ),
                child: Text(
                  l.readerDownloadTitle,
                  textAlign: TextAlign.center,
                  style: theme.type.title1,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s24),
                child: FutureBuilder<PackEntry?>(
                  key: ValueKey<String>(language),
                  future: reader.entry(),
                  builder: (BuildContext context, AsyncSnapshot<PackEntry?> snapshot) {
                    final PackEntry? entry = snapshot.data;
                    final String name = LanguageNames.of(language);
                    final String body = entry == null
                        ? l.readerDownloadBodyNoSize(name)
                        : l.readerDownloadBody(name, _megabytes(l, entry.bytes));
                    return Text(body, textAlign: TextAlign.center, style: theme.type.body);
                  },
                ),
              ),
              SectionHeader(l.readerLanguage),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
                child: AppSegmented<String>(
                  options: <SegmentOption<String>>[
                    for (final String code in LocaleRules.supported)
                      SegmentOption<String>(value: code, label: LanguageNames.of(code)),
                  ],
                  selected: language,
                  onChanged: (String code) => reader.setLanguage(code),
                ),
              ),
              const SizedBox(height: AppSpacing.s24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
                child: PrimaryButton(
                  label: reader.downloading
                      ? l.readerDownloading
                      : (reader.lastResult == null || reader.lastResult == PackInstallResult.installed
                          ? l.readerDownloadButton
                          : l.readerRetry),
                  icon: AppIcons.download,
                  onPressed: reader.downloading || !reader.downloadAllowed ? null : reader.download,
                ),
              ),
              if (_message(l, reader) case final String message)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.s24,
                    AppSpacing.s16,
                    AppSpacing.s24,
                    0,
                  ),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      style: theme.type.footnote.copyWith(color: theme.colors.error),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  static String? _message(AppLocalizations l, ReaderProvider reader) {
    if (!reader.downloadAllowed) return l.readerUnavailable;
    return switch (reader.lastResult) {
      PackInstallResult.offline => l.readerOffline,
      PackInstallResult.corrupt => l.readerCorrupt,
      PackInstallResult.unavailable => l.readerUnavailable,
      PackInstallResult.installed || null => null,
    };
  }

  /// "1.3" for 1,341,410 bytes, with the language's decimal separator.
  static String _megabytes(AppLocalizations l, int bytes) =>
      NumberFormat.decimalPatternDigits(locale: l.localeName, decimalDigits: 1)
          .format(bytes / (1024 * 1024));
}
