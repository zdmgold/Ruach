import 'package:flutter/widgets.dart';
import 'package:ruach/app_scope.dart';
import 'package:ruach/core/models/reader_prefs.dart';
import 'package:ruach/theme/app_theme.dart';

/// Gives the reader's screens the page colours the player chose (white, dark
/// or warm paper) instead of the app theme. Every reader screen uses it, so a
/// page opened from another reader screen looks the same.
class ReaderThemed extends StatelessWidget {
  const ReaderThemed({required this.child, super.key});

  final Widget child;

  static AppThemeData themeFor(ReaderPaper paper) => switch (paper) {
        ReaderPaper.light => AppThemeData.light(),
        ReaderPaper.dark => AppThemeData.dark(),
        ReaderPaper.sepia => AppThemeData.sepia(),
      };

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: scope.reader,
      builder: (BuildContext context, Widget? _) {
        final AppThemeData data = themeFor(scope.reader.prefs.paper);
        return AppTheme(
          data: data,
          child: ColoredBox(color: data.colors.bgPrimary, child: child),
        );
      },
    );
  }
}
