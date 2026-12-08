import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ruach/app_scope.dart';
import 'package:ruach/core/catalog/rivals.dart';
import 'package:ruach/core/catalog/tracks.dart';
import 'package:ruach/core/catalog/vehicles.dart';
import 'package:ruach/core/logic/daily_seed.dart';
import 'package:ruach/core/logic/mode_rules.dart';
import 'package:ruach/core/logic/vehicle_stats.dart';
import 'package:ruach/core/models/power_ups.dart';
import 'package:ruach/core/models/race_config.dart';
import 'package:ruach/core/models/track.dart';
import 'package:ruach/core/models/vec2.dart';
import 'package:ruach/core/models/vehicle.dart';
import 'package:ruach/l10n/app_localizations.dart';
import 'package:ruach/l10n/names.dart';
import 'package:ruach/providers/race_provider.dart';
import 'package:ruach/screens/power_up_panel.dart';
import 'package:ruach/screens/routes.dart';
import 'package:ruach/screens/verse_block.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/theme/icons.dart';
import 'package:ruach/theme/tokens.dart';
import 'package:ruach/utils/formatters.dart';
import 'package:ruach/widgets/app_chip.dart';
import 'package:ruach/widgets/app_row.dart';
import 'package:ruach/widgets/nav_bar.dart';
import 'package:ruach/widgets/primary_button.dart';
import 'package:ruach/widgets/screen_frame.dart';
import 'package:ruach/widgets/section_header.dart';
import 'package:ruach/widgets/star_badge.dart';
import 'package:ruach/widgets/vehicle_picker.dart';

/// Before a race: the track, its verse, the vehicle and the start button.
/// The Daily Run's second and later attempts of a day are "extra": they ask
/// for a rewarded video, unless the player has Remove Ads.
class TrackIntroScreen extends StatefulWidget {
  const TrackIntroScreen({
    required this.mode,
    required this.trackId,
    super.key,
    this.onShare,
    this.weeklyIndex,
  });

  final RaceMode mode;

  /// For the Weekly Circuit: which day's race, 0 to 6.
  final int? weeklyIndex;
  final String trackId;
  final ShareText? onShare;

  @override
  State<TrackIntroScreen> createState() => _TrackIntroScreenState();
}

class _TrackIntroScreenState extends State<TrackIntroScreen> {
  /// A vehicle card with its three stats as pips.
  static VehicleChoice _choice(AppLocalizations l, Vehicle v) {
    final VehicleStats s = VehicleStats.of(v, VehicleCatalog.all);
    VehicleStat stat(String label, int pips) =>
        VehicleStat(label: label, pips: pips, spoken: l.statValue(label, pips, VehicleStats.maxPips));
    return VehicleChoice(
      id: v.id,
      label: vehicleName(l, v.kind),
      kind: v.kind,
      stats: <VehicleStat>[
        stat(l.statSpeed, s.speed),
        stat(l.statHandling, s.handling),
        stat(l.statBoost, s.boost),
      ],
    );
  }

  final int _seed = DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
  bool _busy = false;
  bool _videoUnavailable = false;
  bool _powerUpsOpen = false;

  bool get _isDaily => widget.mode == RaceMode.dailyRun;

  bool get _isWeekly => widget.mode == RaceMode.weeklyCircuit && widget.weeklyIndex != null;

  /// The fixed setup for a Daily Run or a Weekly Circuit day, or null.
  DailyChallenge? _challenge(AppScope scope) {
    if (_isDaily) return scope.daily.challenge;
    if (_isWeekly) return scope.daily.week[widget.weeklyIndex!];
    return null;
  }

  RaceConfig _config(AppScope scope) {
    final Track track = TrackCatalog.byId(widget.trackId)!;
    final DailyChallenge? c = _challenge(scope);
    if (c != null) {
      return ModeRules.build(
        mode: widget.mode,
        track: track,
        vehicle: VehicleCatalog.byId(c.vehicleId)!,
        roster: RivalCatalog.all,
        seed: c.seed,
        laps: c.laps,
      );
    }
    return ModeRules.build(
      mode: widget.mode,
      track: track,
      vehicle: scope.garage.selected,
      roster: RivalCatalog.all,
      seed: _seed,
      upgrades: scope.garage.levels,
    );
  }

  Future<void> _start(AppScope scope) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _videoUnavailable = false;
    });
    final NavigatorState navigator = Navigator.of(context);
    // Starting from here confirms the vehicle shown, so it is not asked again.
    await scope.garage.select(scope.garage.selected.id);
    if (_isDaily && scope.daily.nextAttemptIsExtra && !scope.entitlement.adsRemoved) {
      final bool earned = await scope.ads.showRewarded();
      if (!earned) {
        if (mounted) {
          setState(() {
            _busy = false;
            _videoUnavailable = true;
          });
        }
        return;
      }
    }
    final RaceConfig config = _config(scope);
    if (_isDaily) await scope.daily.startAttempt();
    if (!mounted) return;
    setState(() => _busy = false);
    unawaited(
      navigator.pushNamed(
        Routes.race,
        arguments: RaceArgs(
          config: config,
          wind: _challenge(scope)?.wind ?? Vec2.zero,
          weekly: _isWeekly ? WeeklySlot(scope.daily.weekId, widget.weeklyIndex!) : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final AppLocalizations l = AppLocalizations.of(context);
    final AppThemeData theme = AppTheme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[scope.progress, scope.garage, scope.daily, scope.ads, scope.race]),
      builder: (BuildContext context, Widget? _) {
        final RaceConfig config = _config(scope);
        final Vehicle vehicle = config.vehicle;
        final int stars = scope.progress.value.starsOn(widget.trackId);
        final int? bestMillis = scope.progress.value.bestLapMillis[widget.trackId];
        final bool escape = widget.mode == RaceMode.escapeRun;
        final bool extra = _isDaily && scope.daily.nextAttemptIsExtra && !scope.entitlement.adsRemoved;
        return ScreenFrame(
          navBar: NavBar(
            title: trackName(l, widget.trackId),
            onBack: () => Navigator.of(context).maybePop(),
            backLabel: l.commonBack,
          ),
          children: <Widget>[
            const SizedBox(height: AppSpacing.s16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              child: Wrap(
                spacing: AppSpacing.s8,
                runSpacing: AppSpacing.s8,
                children: <Widget>[
                  AppChip(label: eraName(l, config.track.era), tone: ChipTone.accent),
                  if (!escape) AppChip(label: l.introLaps(config.laps)),
                  if (config.rivals.isNotEmpty) AppChip(label: l.introRivals(config.rivals.length)),
                  if (bestMillis != null)
                    AppChip(label: l.introBestLap(formatLapTime(Duration(milliseconds: bestMillis)))),
                  if (escape && scope.progress.value.escapeRunBestMetres > 0)
                    AppChip(label: l.introEscapeBest(scope.progress.value.escapeRunBestMetres)),
                ],
              ),
            ),
            if (stars > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s8, AppSpacing.s16, 0),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: StarBadge(stars: stars, semanticLabel: l.starsEarned(stars)),
                ),
              ),
            const SizedBox(height: AppSpacing.s16),
            VerseBlock(
              load: () => scope.verses.trackIntro(config.track.id),
              onShare: widget.onShare,
            ),
            const SizedBox(height: AppSpacing.s16),
            if (_challenge(scope) != null)
              AppRow(
                icon: AppIcons.vehicle,
                label: l.introChooseVehicle,
                subtitle: vehicleName(l, vehicle.kind),
              )
            else ...<Widget>[
              SectionHeader(l.introChooseVehicle),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
                child: VehiclePicker(
                  choices: <VehicleChoice>[
                    for (final Vehicle v in scope.garage.owned) _choice(l, v),
                  ],
                  selectedId: vehicle.id,
                  onSelected: (String id) => unawaited(scope.garage.select(id)),
                ),
              ),
            ],
            if (PowerUps.allowedIn(widget.mode) && scope.ads.rewardedAllowed) ...<Widget>[
              const SizedBox(height: AppSpacing.s8),
              AppRow(
                icon: AppIcons.boost,
                label: l.powerUpChip,
                subtitle: l.powerUpNote,
                onTap: () => setState(() => _powerUpsOpen = !_powerUpsOpen),
              ),
              if (_powerUpsOpen)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.s16),
                  child: PowerUpPanel(
                    showHeader: false,
                    onDone: () => setState(() => _powerUpsOpen = false),
                  ),
                ),
            ],
            if (_videoUnavailable)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: Text(
                  l.introExtraUnavailable,
                  style: theme.type.body.copyWith(color: theme.colors.textSecondary),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.s16),
              child: PrimaryButton(
                label: extra ? l.introExtraAttempt : l.introStart,
                icon: extra ? AppIcons.play : null,
                onPressed: _busy ? null : () => unawaited(_start(scope)),
              ),
            ),
          ],
        );
      },
    );
  }
}
