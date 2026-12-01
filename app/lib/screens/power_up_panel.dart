import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ruach/app_scope.dart';
import 'package:ruach/core/models/power_ups.dart';
import 'package:ruach/l10n/app_localizations.dart';
import 'package:ruach/theme/app_icon.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/theme/icons.dart';
import 'package:ruach/theme/tokens.dart';
import 'package:ruach/widgets/app_row.dart';
import 'package:ruach/widgets/primary_button.dart';

/// The opt-in offers before a race: each row is a short video for one more
/// level of a power-up, with no cap. The power-ups are the player's only;
/// rivals never get them.
class PowerUpPanel extends StatefulWidget {
  const PowerUpPanel({required this.onDone, super.key, this.showHeader = true});

  final VoidCallback onDone;

  /// Whether to show the title and note; the results screen already says it.
  final bool showHeader;

  @override
  State<PowerUpPanel> createState() => _PowerUpPanelState();
}

enum _Offer { turbo, fastFill, goldRush }

class _PowerUpPanelState extends State<PowerUpPanel> {
  bool _busy = false;
  bool _unavailable = false;

  Future<void> _watch(AppScope scope, _Offer offer) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _unavailable = false;
    });
    final bool earned = await scope.ads.showRewarded();
    if (!mounted) return;
    if (earned) {
      scope.race.arm(
        turbo: offer == _Offer.turbo ? 1 : 0,
        fastFill: offer == _Offer.fastFill ? 1 : 0,
        goldRush: offer == _Offer.goldRush ? 1 : 0,
      );
    }
    setState(() {
      _busy = false;
      _unavailable = !earned;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final AppLocalizations l = AppLocalizations.of(context);
    final AppThemeData theme = AppTheme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[scope.race, scope.ads]),
      builder: (BuildContext context, Widget? _) {
        final PowerUps armed = scope.race.armed;
        Widget level(int n) => Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (n > 0) ...<Widget>[
                  Text(l.powerUpLevel(n), style: theme.type.callout.copyWith(color: theme.colors.accent)),
                  const SizedBox(width: AppSpacing.s8),
                ],
                DecoratedBox(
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
                        Text(l.powerUpWatch, style: theme.type.callout.copyWith(color: theme.colors.onAccent)),
                      ],
                    ),
                  ),
                ),
              ],
            );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (widget.showHeader) ...<Widget>[
              Text(
                l.powerUpTitle,
                textAlign: TextAlign.center,
                style: theme.type.title2.copyWith(color: theme.colors.textPrimary),
              ),
              const SizedBox(height: AppSpacing.s8),
              Text(
                l.powerUpNote,
                textAlign: TextAlign.center,
                style: theme.type.footnote.copyWith(color: theme.colors.textSecondary),
              ),
              const SizedBox(height: AppSpacing.s16),
            ],
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colors.bgSecondary,
                borderRadius: BorderRadius.circular(AppRadii.card),
              ),
              child: Column(
                children: <Widget>[
                  AppRow(
                    icon: AppIcons.boost,
                    label: l.powerUpTurbo,
                    subtitle: l.powerUpTurboHint,
                    trailing: level(armed.turbo),
                    onTap: _busy ? null : () => unawaited(_watch(scope, _Offer.turbo)),
                  ),
                  AppRow(
                    icon: AppIcons.speed,
                    label: l.powerUpFill,
                    subtitle: l.powerUpFillHint,
                    trailing: level(armed.fastFill),
                    onTap: _busy ? null : () => unawaited(_watch(scope, _Offer.fastFill)),
                  ),
                  AppRow(
                    icon: AppIcons.star,
                    label: l.powerUpGold,
                    subtitle: l.powerUpGoldHint,
                    trailing: level(armed.goldRush),
                    onTap: _busy ? null : () => unawaited(_watch(scope, _Offer.goldRush)),
                  ),
                ],
              ),
            ),
            if (_unavailable || !scope.ads.rewardedReady)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s8),
                child: Text(
                  l.powerUpUnavailable,
                  textAlign: TextAlign.center,
                  style: theme.type.footnote.copyWith(color: theme.colors.textSecondary),
                ),
              ),
            const SizedBox(height: AppSpacing.s16),
            PrimaryButton(label: l.powerUpDone, icon: AppIcons.check, onPressed: widget.onDone),
          ],
        );
      },
    );
  }
}
