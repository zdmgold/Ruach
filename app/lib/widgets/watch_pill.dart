import 'package:flutter/widgets.dart';
import 'package:ruach/theme/app_icon.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/theme/icons.dart';
import 'package:ruach/theme/tokens.dart';

/// The gold "▶ Watch" pill shown on every offer that plays a short video.
class WatchPill extends StatelessWidget {
  const WatchPill({required this.label, super.key, this.busy = false});

  final String label;

  /// True while a video is loading or playing: the pill is dimmed so a tap
  /// is seen to have landed.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    return Opacity(
      opacity: busy ? 0.5 : 1,
      child: DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colors.accent,
        borderRadius: BorderRadius.circular(AppRadii.hero),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AppIcon(AppIcons.play, size: AppIconSizes.rowTrailing, color: theme.colors.onAccent),
            const SizedBox(width: AppSpacing.s8),
            Text(label, style: theme.type.callout.copyWith(color: theme.colors.onAccent)),
          ],
        ),
      ),
    ),
    );
  }
}
