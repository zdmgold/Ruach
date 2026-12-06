import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ruach/app_scope.dart';
import 'package:ruach/core/build_flags.dart';
import 'package:ruach/core/logic/catalog_ids.dart';
import 'package:ruach/core/logic/daily_seed.dart';
import 'package:ruach/core/logic/mode_rules.dart';
import 'package:ruach/core/logic/review_rule.dart';
import 'package:ruach/core/models/power_ups.dart';
import 'package:ruach/core/models/race_config.dart';
import 'package:ruach/core/models/race_result.dart';
import 'package:ruach/core/models/verse.dart';
import 'package:ruach/core/ports/device_ports.dart';
import 'package:ruach/l10n/app_localizations.dart';
import 'package:ruach/providers/feedback_provider.dart';
import 'package:ruach/providers/race_provider.dart';
import 'package:ruach/screens/milestone_block.dart';
import 'package:ruach/screens/power_up_panel.dart';
import 'package:ruach/screens/routes.dart';
import 'package:ruach/screens/score_card.dart';
import 'package:ruach/screens/verse_block.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/theme/icons.dart';
import 'package:ruach/theme/tokens.dart';
import 'package:ruach/utils/formatters.dart';
import 'package:ruach/widgets/app_chip.dart';
import 'package:ruach/widgets/app_row.dart';
import 'package:ruach/widgets/gift_badge.dart';
import 'package:ruach/widgets/nav_bar.dart';
import 'package:ruach/widgets/primary_button.dart';
import 'package:ruach/widgets/screen_frame.dart';
import 'package:ruach/widgets/star_badge.dart';
import 'package:ruach/widgets/watch_pill.dart';

/// After a race: stars, Gifts, a verse, and the ways to go on. The result is
/// saved once when the screen opens; an interstitial may follow the save.
class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key, this.onShare, this.onRequestReview, this.feedback});

  /// Sounds and haptics for the reveal; none when null.
  final FeedbackProvider? feedback;

  /// Time between one star appearing and the next.
  static const Duration starStep = Duration(milliseconds: 300);

  /// Time between Gift count-up ticks.
  static const Duration giftStep = Duration(milliseconds: 60);

  final ShareText? onShare;

  /// Asks the store for a rating (supplied by the shell). Called at most once,
  /// after a podium finish (see `ReviewRule`).
  final Future<void> Function()? onRequestReview;

  /// A short pause so the result is on screen before any rating prompt.
  static const Duration reviewDelay = Duration(milliseconds: 1500);

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  bool _started = false;
  bool _saved = false;
  bool _powerUpsOpen = false;
  StreakUpdate? _streak;
  Timer? _reveal;
  int _starsShown = 0;
  int _giftsShown = 0;
  bool _doubling = false;
  bool _doubleFailed = false;

  @override
  void dispose() {
    _reveal?.cancel();
    super.dispose();
  }

  /// Shows the stars one by one, then counts the Gifts up. With Reduce Motion
  /// everything is shown at once. Spoken labels always carry the final values.
  void _startReveal(RaceResult r, int gifts, bool instant) {
    if (instant) {
      setState(() {
        _starsShown = r.stars;
        _giftsShown = gifts;
      });
      return;
    }
    final FeedbackProvider? feedback = widget.feedback;
    final int stride = gifts > 15 ? (gifts / 15).ceil() : 1;
    _reveal = Timer.periodic(ResultScreen.starStep, (Timer t) {
      if (!mounted) return;
      if (_starsShown < r.stars) {
        setState(() => _starsShown += 1);
        feedback?.sound(SoundEffect.star);
        feedback?.haptic(HapticKind.light);
        return;
      }
      t.cancel();
      if (gifts <= 0) return;
      feedback?.sound(SoundEffect.gift);
      _reveal = Timer.periodic(ResultScreen.giftStep, (Timer g) {
        if (!mounted) return;
        setState(() {
          _giftsShown = (_giftsShown + stride).clamp(0, gifts).toInt();
          if (_giftsShown >= gifts) {
                g.cancel();
          }
        });
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_save(AppScope.of(context)));
  }

  Future<void> _save(AppScope scope) async {
    await scope.race.commit();
    final RaceResult? result = scope.race.result;
    StreakUpdate? streak;
    if (result != null && result.mode == RaceMode.dailyRun && result.player.finished) {
      streak = await scope.daily.complete(result.playerPosition);
    }
    if (!mounted) return;
    setState(() {
      _saved = true;
      _streak = streak;
    });
    if (result != null) {
      _startReveal(
        result,
        scope.race.giftsGained,
        MediaQuery.disableAnimationsOf(context),
      );
    }
    final bool askReview = result != null &&
        widget.onRequestReview != null &&
        ReviewRule.shouldAsk(scope.progress.value, result);
    if (askReview) {
      // A rating prompt and an ad never come together.
      await scope.progress.markReviewAsked();
      await Future<void>.delayed(ResultScreen.reviewDelay);
      if (mounted) await widget.onRequestReview!();
      return;
    }
    final bool dailyAfterFirst =
        result?.mode == RaceMode.dailyRun && scope.daily.attemptsToday >= 1;
    await scope.ads.maybeShowInterstitial(
      afterFirstDailyAttempt: dailyAfterFirst,
      racesFinished: scope.progress.value.racesFinished,
      watchedRewardedThisRace: !scope.race.used.isNone,
    );
  }

  Future<void> _doubleGifts(AppScope scope) async {
    if (_doubling) return;
    setState(() {
      _doubling = true;
      _doubleFailed = false;
    });
    final bool earned = await scope.ads.showRewarded();
    if (earned) {
      final int extra = await scope.race.doubleGifts();
      if (mounted && extra > 0) setState(() => _giftsShown += extra);
    }
    if (!mounted) return;
    setState(() {
      _doubling = false;
      _doubleFailed = !earned;
    });
  }

  VerseMoment _moment(RaceResult r) {
    if (r.playerWon) return VerseMoment.win;
    if (r.player.finished && r.playerPosition <= 3) return VerseMoment.podium;
    return VerseMoment.encouragement;
  }

  void _home() => unawaited(
        Navigator.of(context).pushNamedAndRemoveUntil(Routes.home, (Route<void> _) => false),
      );

  /// Daily and Weekly races have a fixed setup, so they go back through
  /// their own screen; every other race starts at once.
  void _again(RaceResult r) {
    final bool fixed = r.mode == RaceMode.dailyRun || r.mode == RaceMode.weeklyCircuit;
    unawaited(
      fixed
          ? Navigator.of(context).pushReplacementNamed(
              Routes.trackIntro,
              arguments: TrackIntroArgs(
                mode: r.mode,
                trackId: r.trackId,
                weeklyIndex: AppScope.of(context).race.weekly?.index,
              ),
            )
          : Navigator.of(context).pushReplacementNamed(
              Routes.beforeRace,
              arguments: PlayArgs(mode: r.mode, trackId: r.trackId),
            ),
    );
  }

  void _next(String trackId) => unawaited(
        Navigator.of(context).pushReplacementNamed(
          Routes.beforeRace,
          arguments: PlayArgs(mode: RaceMode.journey, trackId: trackId),
        ),
      );

  /// The next Journey track after [trackId], if there is one and it is open.
  String? _nextTrack(AppScope scope, RaceResult r) {
    if (r.mode != RaceMode.journey || r.stars == 0) return null;
    final int i = TrackIds.journey.indexOf(r.trackId);
    if (i < 0 || i + 1 >= TrackIds.journey.length) return null;
    final String next = TrackIds.journey[i + 1];
    return Unlocks.track(next, scope.progress.value) ? next : null;
  }

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final AppLocalizations l = AppLocalizations.of(context);
    final AppThemeData theme = AppTheme.of(context);
    final RaceProvider race = scope.race;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[race, scope.ads, scope.progress]),
      builder: (BuildContext context, Widget? _) {
        final RaceResult? r = race.result;
        final NavBar navBar = NavBar(
          title: l.appName,
          onBack: _home,
          backLabel: l.resultHome,
        );
        if (r == null) {
          return ScreenFrame(navBar: navBar, children: const <Widget>[]);
        }
        final bool escape = r.mode == RaceMode.escapeRun;
        final int gifts = race.giftsGained;
        final String? next = _saved ? _nextTrack(scope, r) : null;
        final Duration? best = r.player.bestLap;
        final String headline = r.playerWon
            ? l.resultWon
            : (r.player.finished && r.playerPosition <= 3 ? l.resultPodium : l.resultFinished);
        final RaceConfig? config = race.simulation?.config;
        final bool canBoost = _saved && config != null && PowerUps.allowedIn(r.mode) && scope.ads.rewardedAllowed;
        return ScreenFrame(
          bannerHeight: scope.ads.bannersAllowed ? 50 : 0,
          navBar: navBar,
          children: <Widget>[
            const SizedBox(height: AppSpacing.s24),
            Center(
              child: Text(
                headline,
                textAlign: TextAlign.center,
                style: theme.type.title1.copyWith(color: theme.colors.textPrimary),
              ),
            ),
            if (!escape) ...<Widget>[
              const SizedBox(height: AppSpacing.s16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
                child: ScoreCard(result: r, showPlace: r.mode != RaceMode.timeTrial),
              ),
            ],
            const SizedBox(height: AppSpacing.s16),
            Center(
              child: StarBadge(
                stars: _starsShown,
                semanticLabel: l.starsEarned(r.stars),
                size: AppIconSizes.hero,
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.s8,
                runSpacing: AppSpacing.s8,
                children: <Widget>[
                  if (escape)
                    AppChip(label: l.resultEscapeDistance(race.escapeMetres.floor()))
                  else
                    AppChip(
                      label: l.resultPosition(r.playerPosition, r.standings.length),
                      tone: ChipTone.accent,
                    ),
                  if (best != null)
                    AppChip(
                      label: l.resultTime(formatLapTime(best)),
                      tone: race.newBestLap ? ChipTone.accent : ChipTone.neutral,
                    ),
                  if (race.newBestLap) AppChip(label: l.resultNewBest, tone: ChipTone.accent),
                  if (_saved && race.bestPoints > 0)
                    AppChip(
                      label: race.newBestPoints ? l.resultNewBestPoints(race.bestPoints) : l.resultBestPoints(race.bestPoints),
                      tone: race.newBestPoints ? ChipTone.accent : ChipTone.neutral,
                    ),
                  if (_streak != null && _streak!.counted)
                    AppChip(label: l.streakDays(_streak!.current), tone: ChipTone.accent),
                  if (gifts > 0)
                    GiftBadge(count: _giftsShown, semanticLabel: l.giftCountSemantic(gifts)),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (next != null)
                    PrimaryButton(label: l.resultNextTrack, onPressed: () => _next(next)),
                  if (next != null) const SizedBox(height: AppSpacing.s8),
                  PrimaryButton(label: l.resultRaceAgain, onPressed: () => _again(r)),
                  const SizedBox(height: AppSpacing.s8),
                  if (_saved && gifts > 0 && !race.giftsDoubled && scope.ads.rewardedAllowed)
                    AppRow(
                      icon: AppIcons.gift,
                      label: l.resultDoubleGifts(gifts),
                      trailing: WatchPill(label: l.powerUpWatch, busy: _doubling),
                      onTap: () => unawaited(_doubleGifts(scope)),
                    ),
                  if (_doubleFailed)
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.s8),
                      child: Text(
                        l.powerUpUnavailable,
                        textAlign: TextAlign.center,
                        style: AppTheme.of(context).type.footnote.copyWith(
                              color: AppTheme.of(context).colors.textSecondary,
                            ),
                      ),
                    ),
                  if (canBoost)
                    AppRow(
                      icon: AppIcons.boost,
                      label: l.powerUpChip,
                      subtitle: l.powerUpNote,
                      onTap: () => setState(() => _powerUpsOpen = !_powerUpsOpen),
                    ),
                  if (canBoost && _powerUpsOpen)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
                      child: PowerUpPanel(showHeader: false, onDone: () => setState(() => _powerUpsOpen = false)),
                    ),
                  AppRow(label: l.resultHome, onTap: _home),
                ],
              ),
            ),
            if (testBuild) ...<Widget>[
              const SizedBox(height: AppSpacing.s16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
                child: Text(
                  l.testStats(r.dropsTaken, r.dropsTotal, r.emptyBoostTaps, r.maxBehindMetres.round(), r.comebackCount),
                  textAlign: TextAlign.center,
                  style: theme.type.footnote.copyWith(color: theme.colors.textSecondary),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.s24),
            VerseBlock(
              load: () => scope.verses.pick(_moment(r), seed: r.seed),
              onShare: widget.onShare,
            ),
            MilestoneSlot(enabled: _saved, onShare: widget.onShare),
          ],
        );
      },
    );
  }
}
