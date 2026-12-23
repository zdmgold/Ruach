import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:ruach/app_scope.dart';
import 'package:ruach/core/build_flags.dart';
import 'package:ruach/core/catalog/tracks.dart';
import 'package:ruach/core/catalog/vehicles.dart';
import 'package:ruach/core/logic/ai_driver.dart';
import 'package:ruach/core/logic/input_strategy.dart';
import 'package:ruach/core/logic/mode_rules.dart';
import 'package:ruach/core/logic/race_cues.dart';
import 'package:ruach/core/logic/race_rules.dart';
import 'package:ruach/core/models/power_ups.dart';
import 'package:ruach/core/models/race_config.dart';
import 'package:ruach/core/models/rival.dart';
import 'package:ruach/core/models/settings.dart';
import 'package:ruach/core/models/vehicle.dart';
import 'package:ruach/game/hud_layer.dart';
import 'package:ruach/game/input_layer.dart';
import 'package:ruach/game/race_game.dart';
import 'package:ruach/game3d/race_scene.dart';
import 'package:ruach/l10n/app_localizations.dart';
import 'package:ruach/providers/feedback_provider.dart';
import 'package:ruach/providers/race_provider.dart';
import 'package:ruach/screens/power_up_panel.dart';
import 'package:ruach/screens/routes.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/theme/icons.dart';
import 'package:ruach/theme/tokens.dart';
import 'package:ruach/widgets/app_row.dart';
import 'package:ruach/widgets/primary_button.dart';

/// The race: the game view with the HUD and the controls over it. Leaving the
/// app pauses the race. There are no ads and no verses during a race.
class RaceScreen extends StatefulWidget {
  const RaceScreen({
    required this.args,
    super.key,
    this.tilt,
    this.tiltAvailable = true,
    this.feedback,
  });

  /// Race sounds and haptics; none when null.
  final FeedbackProvider? feedback;

  final RaceArgs args;

  /// Roll angle stream for tilt steering, from the app shell.
  final Stream<double>? tilt;
  final bool tiltAvailable;

  @override
  State<RaceScreen> createState() => _RaceScreenState();
}

class _RaceScreenState extends State<RaceScreen> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final InputController _controller;

  /// Test builds started with `RUACH_LOOK=track:N` let the AI drive the player
  /// round track N, so the layout can be filmed on an emulator.
  AiDriver? _autoDriver;
  RaceGame? _game;
  RaceProvider? _race;
  /// The 3D world has loaded. Until then the clock, countdown and music wait,
  /// so nothing plays behind the loading ring.
  bool _sceneReady = !threeD;
  bool _confirmQuit = false;
  bool _powerUps = false;
  bool _left = false;
  Ticker? _ticker;
  Duration _last = Duration.zero;
  RaceCueDetector _cues = RaceCueDetector();

  /// A long frame (the app was stalled) is stepped as at most this long.
  static const double _maxFrame = 0.1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_game != null) return;
    final AppScope scope = AppScope.of(context);
    final RaceProvider race = scope.race;
    _race = race;
    _controller = InputController(InputStrategies.create(scope.settings.value));
    _begin(race);
    _game = RaceGame(
      race: race,
      readInput: _controller.read,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      drivesRace: false,
    );
    _ticker = createTicker(_onTick)..start();
    race.addListener(_onRace);
  }

  void _onTick(Duration elapsed) {
    final double dt = ((elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond)
        .clamp(0.0, _maxFrame)
        .toDouble();
    _last = elapsed;
    final RaceProvider? race = _race;
    if (race != null && race.isRunning && _sceneReady) {
      final RaceSimulation? live = race.simulation;
      final AiDriver? auto = _autoDriver;
      race.advance(dt, auto != null && live != null ? auto.drive(live, live.player) : _controller.read(dt));
      final FeedbackProvider? feedback = widget.feedback;
      final RaceSimulation? sim = race.simulation;
      if (feedback != null && sim != null) {
        for (final RaceCue cue in _cues.poll(sim)) {
          feedback.cue(cue);
        }
      }
    }
  }

  void _begin(RaceProvider race) {
    _controller.reset();
    _cues = RaceCueDetector();
    if (!threeD) widget.feedback?.startMusic();
    RaceConfig config = widget.args.config;
    if (testBuild && testLook == 'escape') {
      config = ModeRules.build(
        mode: RaceMode.escapeRun,
        track: TrackCatalog.all[1],
        vehicle: config.vehicle,
        roster: const <Rival>[],
        seed: 1,
      );
    }
    if (testBuild && testLook.startsWith('track:')) {
      final List<String> parts = testLook.substring(6).split(':');
      final int n = int.tryParse(parts.first) ?? 1;
      config = ModeRules.build(
        mode: RaceMode.quickRace,
        track: TrackCatalog.all[(n - 1).clamp(0, 15)],
        // `track:16:roadster` / `:hatch` / `:4x4` film the car classes.
        vehicle: parts.length > 1
            ? <String, Vehicle>{
                'roadster': VehicleCatalog.roadster,
                'hatch': VehicleCatalog.hatch,
                '4x4': VehicleCatalog.utility4x4,
              }[parts[1]] ?? config.vehicle
            : config.vehicle,
        roster: config.rivals,
        seed: 1,
      );
      _autoDriver = AiDriver.forRace(config).first;
    }
    race.start(
      config,
      wind: widget.args.wind,
      startingBoost: widget.args.startingBoost,
      weekly: widget.args.weekly,
    );
  }

  void _onSceneReady(bool ready) {
    _sceneReady = ready;
    if (ready) widget.feedback?.startMusic();
  }

  void _onRace() {
    final RaceProvider? race = _race;
    if (race == null || _left || race.stage != RaceStage.finished) return;
    _left = true;
    unawaited(Navigator.of(context).pushReplacementNamed(Routes.result));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _controller.reset();
      _race?.pause();
      widget.feedback?.pause();
    } else {
      widget.feedback?.resume();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _race?.removeListener(_onRace);
    _ticker?.dispose();
    widget.feedback?.stopMusic();
    super.dispose();
  }

  void _resume() {
    _controller.reset();
    setState(() => _confirmQuit = false);
    _race?.resume();
  }

  void _restart() {
    final RaceProvider? race = _race;
    if (race == null) return;
    setState(() => _confirmQuit = false);
    race.rearmLast();
    _begin(race);
  }

  void _openPowerUps() {
    _controller.reset();
    _race?.pause();
    setState(() => _powerUps = true);
  }

  /// Closing the panel starts the race again when power-ups were added, so
  /// they are in place from the first second, otherwise it carries on.
  void _closePowerUps() {
    final RaceProvider? race = _race;
    if (race == null) return;
    setState(() => _powerUps = false);
    if (race.armed.isNone) {
      _resume();
    } else {
      final PowerUps added = race.armed;
      race.rearmLast();
      race.arm(turbo: added.turbo, fastFill: added.fastFill, goldRush: added.goldRush);
      _begin(race);
    }
  }

  void _quit() {
    _left = true;
    _race?.abandon();
    unawaited(Navigator.of(context).pushNamedAndRemoveUntil(Routes.home, (_) => false));
  }

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final AppLocalizations l = AppLocalizations.of(context);
    final RaceProvider race = scope.race;
    final Settings settings = scope.settings.value;
    final RaceGame game = _game!;
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: threeD ? RaceScene3D(race: race, onReady: _onSceneReady) : GameWidget<RaceGame>(game: game),
        ),
        Positioned.fill(
          child: InputLayer(
            changes: race,
            boostReady: () => race.simulation?.player.meter.canSpend ?? false,
            boostFill: () => race.simulation?.player.meter.fill ?? 0,
            controller: _controller,
            settings: settings,
            tilt: widget.tilt,
            tiltAvailable: widget.tiltAvailable,
            labels: InputLabels(
              steerLeft: l.inputSteerLeft,
              steerRight: l.inputSteerRight,
              brake: l.inputBrake,
              boost: l.inputBoost,
              tiltFallback: l.inputTiltFallback,
              touchHint: l.inputTouchHint,
            ),
          ),
        ),
        // The HUD sits above the input layer: the input layer covers the whole
        // screen and would otherwise swallow taps on the pause button.
        Positioned.fill(
          child: HudLayer(
            race: race,
            onPause: race.pause,
            labels: HudLabels(
              position: l.hudPosition,
              lap: l.hudLap,
              boost: l.hudBoost,
              boostValue: l.hudBoostValue,
              go: l.hudGo,
              escapeDistance: l.hudEscapeDistance,
              pause: l.hudPause,
              minimap: l.hudMinimap,
              positionSemantic: l.hudPositionSemantic,
              lapSemantic: l.hudLapSemantic,
              timeSemantic: l.hudTimeSemantic,
              drops: l.hudDrops,
              dropsSemantic: l.hudDropsSemantic,
              pointsPop: l.hudPointsPop,
            ),
          ),
        ),
        ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[race, scope.ads]),
          builder: (BuildContext context, Widget? _) {
            final RaceSimulation? sim = race.simulation;
            final bool offer = !_powerUps &&
                sim != null &&
                race.stage == RaceStage.running &&
                sim.phase == RacePhase.countdown &&
                PowerUps.allowedIn(sim.config.mode) &&
                scope.ads.rewardedAllowed;
            if (!offer) return const SizedBox.shrink();
            return Align(
              alignment: const Alignment(0, 0.5),
              child: PrimaryButton(
                label: l.powerUpChip,
                icon: AppIcons.boost,
                expand: false,
                onPressed: _openPowerUps,
              ),
            );
          },
        ),
        if (_powerUps)
          Positioned.fill(
            child: ColoredBox(
              color: AppTheme.of(context).colors.bgPrimary.withValues(alpha: 0.92),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.s24),
                    child: PowerUpPanel(onDone: _closePowerUps),
                  ),
                ),
              ),
            ),
          ),
        ListenableBuilder(
          listenable: race,
          builder: (BuildContext context, Widget? _) {
            if (race.stage != RaceStage.paused || _powerUps) return const SizedBox.shrink();
            return Positioned.fill(
              child: _PauseMenu(
                confirmQuit: _confirmQuit,
                onResume: _resume,
                onRestart: _restart,
                onQuit: () => setState(() => _confirmQuit = true),
                onConfirmQuit: _quit,
                onCancelQuit: () => setState(() => _confirmQuit = false),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _PauseMenu extends StatelessWidget {
  const _PauseMenu({
    required this.confirmQuit,
    required this.onResume,
    required this.onRestart,
    required this.onQuit,
    required this.onConfirmQuit,
    required this.onCancelQuit,
  });

  final bool confirmQuit;
  final VoidCallback onResume;
  final VoidCallback onRestart;
  final VoidCallback onQuit;
  final VoidCallback onConfirmQuit;
  final VoidCallback onCancelQuit;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppThemeData theme = AppTheme.of(context);
    return ColoredBox(
      color: theme.colors.bgPrimary.withValues(alpha: 0.88),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s24),
            child: Semantics(
              container: true,
              scopesRoute: true,
              explicitChildNodes: true,
              label: l.pauseTitle,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: confirmQuit
                    ? <Widget>[
                        Text(
                          l.pauseQuitConfirm,
                          textAlign: TextAlign.center,
                          style: theme.type.body.copyWith(color: theme.colors.textPrimary),
                        ),
                        const SizedBox(height: AppSpacing.s16),
                        PrimaryButton(label: l.pauseQuit, onPressed: onConfirmQuit),
                        AppRow(label: l.commonBack, onTap: onCancelQuit),
                      ]
                    : <Widget>[
                        Text(
                          l.pauseTitle,
                          textAlign: TextAlign.center,
                          style: theme.type.title2.copyWith(color: theme.colors.textPrimary),
                        ),
                        const SizedBox(height: AppSpacing.s16),
                        PrimaryButton(label: l.pauseResume, onPressed: onResume),
                        AppRow(label: l.pauseRestart, onTap: onRestart),
                        AppRow(label: l.pauseQuit, onTap: onQuit),
                      ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
