import 'package:flutter/widgets.dart';
import 'package:ruach/core/logic/race_score.dart';
import 'package:ruach/core/models/race_result.dart';
import 'package:ruach/l10n/app_localizations.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/theme/tokens.dart';

/// The points of a finished race, shown at the top of the result: a big total
/// and one line each for the finishing place, the golden drops and the full
/// lines, with the points each one gave.
class ScoreCard extends StatelessWidget {
  const ScoreCard({required this.result, this.showPlace = true, super.key});

  final RaceResult result;

  /// False in modes where the finishing place gives no points.
  final bool showPlace;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppThemeData theme = AppTheme.of(context);
    final RacerStanding me = result.player;
    final int place = showPlace ? RaceScore.forPlace(me.position, finished: me.finished) : 0;
    final int drops = RaceScore.forDrops(result.dropsTaken, multiplier: result.pointsMultiplier);
    final int lines = RaceScore.forLines(result.fullLines, multiplier: result.pointsMultiplier);
    final int total = place + drops + lines;
    return Semantics(
      container: true,
      label: l.resultScoreTotal,
      value: total.toString(),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colors.bgSecondary,
          borderRadius: BorderRadius.circular(AppRadii.chip),
          border: Border.all(color: WorldColors.orbCore, width: 3),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                l.resultScoreTitle,
                textAlign: TextAlign.center,
                style: theme.type.callout.copyWith(color: theme.colors.textSecondary),
              ),
              Text(
                total.toString(),
                textAlign: TextAlign.center,
                style: theme.type.display.copyWith(color: theme.colors.accent, fontSize: 56),
              ),
              const SizedBox(height: AppSpacing.s8),
              if (showPlace)
                _Line(label: l.resultScorePlace, detail: me.position.toString(), points: place),
              _Line(
                label: l.resultScoreDrops,
                detail: l.hudDrops(result.dropsTaken, result.dropsTotal),
                points: drops,
              ),
              _Line(label: l.resultScoreLines, detail: result.fullLines.toString(), points: lines),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.detail, required this.points});

  final String label;
  final String detail;
  final int points;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: theme.type.callout)),
          Text(detail, style: theme.type.callout.copyWith(color: theme.colors.textSecondary)),
          const SizedBox(width: AppSpacing.s16),
          SizedBox(
            width: 64,
            child: Text(
              points.toString(),
              textAlign: TextAlign.end,
              style: theme.type.callout.copyWith(color: theme.colors.accent),
            ),
          ),
        ],
      ),
    );
  }
}
