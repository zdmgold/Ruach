import 'dart:math' as math;

import 'package:ruach/core/catalog/track_outline.dart';
import 'package:ruach/core/catalog/vehicles.dart';
import 'package:ruach/core/logic/catalog_ids.dart';
import 'package:ruach/core/logic/par_estimator.dart';
import 'package:ruach/core/models/track.dart';
import 'package:ruach/core/models/vec2.dart';
import 'package:ruach/core/models/vehicle.dart';

/// One sine wave added to a track's outline: [k] bumps around the loop of
/// relative size [amplitude], starting at [phase] radians.
final class Harmonic {
  const Harmonic(this.k, this.amplitude, this.phase);

  final int k;
  final double amplitude;
  final double phase;
}

/// The recipe for a track's outline and surfaces. The outline is a closed
/// loop `r(angle) = 1 + sum of harmonics`, stretched to [radiusX] by [radiusY]
/// metres; because it is star-shaped it can never cross itself. The recipe is
/// plain data, and the catalog turns it into a [Track].
final class TrackSpec {
  const TrackSpec({
    required this.id,
    required this.number,
    this.radiusX = 0,
    this.radiusY = 0,
    this.harmonics = const <Harmonic>[],
    this.anchors,
    this.fillet,
    required this.width,
    this.widthWobble = 0.08,
    this.baseSurface = SurfaceType.asphalt,
    this.zones = const <SurfaceZone>[],
    this.pursuit = false,
    this.scenery = const <String>[],
  });

  final String id;
  final int number;
  final double radiusX;
  final double radiusY;
  final List<Harmonic> harmonics;

  /// Anchor points of a hand-shaped outline; when set, it replaces the oval
  /// recipe. It is rounded with circular arcs of radius [fillet], or by corner
  /// cutting when [fillet] is null (see `TrackOutline`).
  final List<Vec2>? anchors;
  final double? fillet;

  /// Road width in metres.
  final double width;

  /// How much the width varies around the lap, as a share of [width].
  final double widthWobble;

  final SurfaceType baseSurface;
  final List<SurfaceZone> zones;
  final bool pursuit;
  final List<String> scenery;
}

/// The 16 tracks and 12 Now variants (blueprint section 2).
abstract final class TrackCatalog {
  static const int pointCount = 72;

  static const List<TrackSpec> specs = <TrackSpec>[
    TrackSpec(
      id: 'nile_banks', number: 1, radiusX: 215, radiusY: 125, width: 19, widthWobble: 0.05,
      harmonics: <Harmonic>[Harmonic(2, 0.04, 0.3), Harmonic(3, 0.02, 1.1)],
      baseSurface: SurfaceType.dirt, scenery: <String>['reeds', 'palms', 'river'],
    ),
    TrackSpec(
      id: 'red_sea_crossing', number: 2, radiusX: 300, radiusY: 115, width: 18, widthWobble: 0.05,
      harmonics: <Harmonic>[Harmonic(2, 0.02, 1.0), Harmonic(3, 0.015, 0.4)],
      baseSurface: SurfaceType.sand, pursuit: true,
      zones: <SurfaceZone>[SurfaceZone(startFraction: 0.42, endFraction: 0.52, surface: SurfaceType.ford)],
      scenery: <String>['tide', 'dust_wall', 'dunes'],
    ),
    TrackSpec(
      id: 'sinai_wilderness', number: 3, width: 18, widthWobble: 0.1,
      anchors: <Vec2>[Vec2(-260, -120), Vec2(150, -150), Vec2(310, -20), Vec2(230, 140), Vec2(-30, 70), Vec2(-260, 160)], fillet: 70,
      baseSurface: SurfaceType.sand,
      zones: <SurfaceZone>[SurfaceZone(startFraction: 0.1, endFraction: 0.3, surface: SurfaceType.dirt)],
      scenery: <String>['mountain', 'dunes', 'scrub'],
    ),
    TrackSpec(
      id: 'jordan_crossing', number: 4, width: 16, widthWobble: 0.1,
      anchors: <Vec2>[Vec2(-305, -48.8), Vec2(-134.2, -146.4), Vec2(73.2, -109.8), Vec2(280.6, -146.4), Vec2(353.8, 36.6), Vec2(134.2, 134.2), Vec2(-97.6, 73.2), Vec2(-268.4, 158.6)],
      baseSurface: SurfaceType.dirt,
      zones: <SurfaceZone>[
        SurfaceZone(startFraction: 0.22, endFraction: 0.3, surface: SurfaceType.ford),
        SurfaceZone(startFraction: 0.66, endFraction: 0.73, surface: SurfaceType.ford),
      ],
      scenery: <String>['river', 'reeds', 'hills'],
    ),
    TrackSpec(
      id: 'valley_of_elah', number: 5, width: 12, widthWobble: 0.12,
      anchors: <Vec2>[Vec2(-330, -120), Vec2(100, -120), Vec2(330, -40), Vec2(330, 100), Vec2(120, 100), Vec2(-100, 10), Vec2(-330, 60)], fillet: 60,
      baseSurface: SurfaceType.dirt, scenery: <String>['valley', 'oaks', 'stream'],
    ),
    TrackSpec(
      id: 'carmel_ridge', number: 6, width: 14, widthWobble: 0.15,
      anchors: <Vec2>[Vec2(-268.8, 67.2), Vec2(-190.4, -100.8), Vec2(-44.8, 11.2), Vec2(67.2, -134.4), Vec2(235.2, -100.8), Vec2(302.4, 44.8), Vec2(145.6, 145.6), Vec2(-67.2, 112)],
      baseSurface: SurfaceType.dirt,
      zones: <SurfaceZone>[SurfaceZone(startFraction: 0.55, endFraction: 0.7, surface: SurfaceType.stone)],
      scenery: <String>['ridge', 'pines', 'sea_view'],
    ),
    TrackSpec(
      id: 'jerusalem_ascent', number: 7, width: 13, widthWobble: 0.2,
      anchors: <Vec2>[Vec2(-270, -130), Vec2(100, -130), Vec2(100, -10), Vec2(-100, -10), Vec2(-100, 110), Vec2(270, 110), Vec2(270, 225), Vec2(-270, 225)], fillet: 60,
      baseSurface: SurfaceType.stone,
      zones: <SurfaceZone>[SurfaceZone(startFraction: 0.3, endFraction: 0.5, surface: SurfaceType.cobble)],
      scenery: <String>['stone_steps', 'walls', 'olives'],
    ),
    TrackSpec(
      id: 'babylon_gates', number: 8, width: 14, widthWobble: 0.25,
      anchors: <Vec2>[Vec2(-300, -130), Vec2(300, -130), Vec2(300, 130), Vec2(150, 130), Vec2(150, 10), Vec2(30, 10), Vec2(30, 130), Vec2(-300, 130)], fillet: 70,
      baseSurface: SurfaceType.stone, pursuit: true,
      zones: <SurfaceZone>[SurfaceZone(startFraction: 0.75, endFraction: 0.9, surface: SurfaceType.dirt)],
      scenery: <String>['gates', 'canal', 'dust_wall'],
    ),
    TrackSpec(
      id: 'galilee_shore', number: 9, width: 16, widthWobble: 0.08,
      anchors: <Vec2>[Vec2(-280, 100), Vec2(-280, -90), Vec2(60, -140), Vec2(280, -100), Vec2(280, 40), Vec2(160, 40), Vec2(120, 150), Vec2(-20, 200)], fillet: 70,
      baseSurface: SurfaceType.dirt,
      zones: <SurfaceZone>[SurfaceZone(startFraction: 0.5, endFraction: 0.65, surface: SurfaceType.sand)],
      scenery: <String>['lake', 'boats', 'reeds'],
    ),
    TrackSpec(
      id: 'damascus_road', number: 10, width: 15, widthWobble: 0.15,
      anchors: <Vec2>[Vec2(-280, 60), Vec2(-280, -140), Vec2(200, -140), Vec2(300, -60), Vec2(300, 40), Vec2(200, 100), Vec2(50, 110), Vec2(50, -20), Vec2(-80, -20), Vec2(-80, 200), Vec2(-280, 200)], fillet: 62,
      baseSurface: SurfaceType.cobble,
      zones: <SurfaceZone>[SurfaceZone(startFraction: 0.6, endFraction: 0.78, surface: SurfaceType.dirt)],
      scenery: <String>['orchard', 'walls', 'caravan_road'],
    ),
    TrackSpec(
      id: 'antioch_way', number: 11, width: 14, widthWobble: 0.2,
      anchors: <Vec2>[Vec2(-320, -60), Vec2(-100, -150), Vec2(0, -30), Vec2(160, -150), Vec2(330, -60), Vec2(330, 100), Vec2(150, 170), Vec2(0, 60), Vec2(-130, 170), Vec2(-320, 100)], fillet: 60,
      baseSurface: SurfaceType.cobble,
      zones: <SurfaceZone>[
        SurfaceZone(startFraction: 0.2, endFraction: 0.32, surface: SurfaceType.dirt),
        SurfaceZone(startFraction: 0.62, endFraction: 0.72, surface: SurfaceType.sand),
      ],
      scenery: <String>['market', 'columns', 'harbour'],
    ),
    TrackSpec(
      id: 'appian_way', number: 12, radiusX: 310, radiusY: 135, width: 17, widthWobble: 0.05,
      harmonics: <Harmonic>[Harmonic(2, 0.04, 0.7), Harmonic(4, 0.015, 0.9)],
      baseSurface: SurfaceType.cobble, scenery: <String>['cypress', 'milestones', 'tombs'],
    ),
    TrackSpec(
      id: 'desert_pass', number: 13, width: 15, widthWobble: 0.15,
      anchors: <Vec2>[Vec2(-340, 40), Vec2(-190, -140), Vec2(-20, -40), Vec2(150, -170), Vec2(330, -80), Vec2(310, 70), Vec2(130, 160), Vec2(-60, 80), Vec2(-220, 170)],
      baseSurface: SurfaceType.asphalt,
      zones: <SurfaceZone>[SurfaceZone(startFraction: 0.35, endFraction: 0.48, surface: SurfaceType.sand)],
      scenery: <String>['mesas', 'cacti', 'guardrails'],
    ),
    TrackSpec(
      id: 'lakeside_drive', number: 14, width: 16, widthWobble: 0.08,
      anchors: <Vec2>[Vec2(-310, 0), Vec2(-180, -140), Vec2(60, -150), Vec2(250, -110), Vec2(330, 10), Vec2(220, 90), Vec2(120, 10), Vec2(-10, 10), Vec2(-70, 110), Vec2(-230, 150)],
      baseSurface: SurfaceType.asphalt, scenery: <String>['lake', 'pines', 'lamps'],
    ),
    TrackSpec(
      id: 'coast_highway', number: 15, width: 15, widthWobble: 0.18,
      anchors: <Vec2>[Vec2(-350, -90), Vec2(-150, -150), Vec2(30, -70), Vec2(170, -160), Vec2(340, -110), Vec2(360, 0), Vec2(200, 40), Vec2(60, 120), Vec2(-110, 40), Vec2(-250, 130), Vec2(-360, 70)],
      baseSurface: SurfaceType.asphalt,
      zones: <SurfaceZone>[SurfaceZone(startFraction: 0.8, endFraction: 0.9, surface: SurfaceType.sand)],
      scenery: <String>['sea', 'palms', 'guardrails'],
    ),
    TrackSpec(
      id: 'highland_switchbacks', number: 16, width: 13, widthWobble: 0.2,
      anchors: <Vec2>[Vec2(-140, -110), Vec2(140, -110), Vec2(140, 0), Vec2(-140, 0), Vec2(-140, 120), Vec2(240, 120), Vec2(240, -240), Vec2(-240, -240), Vec2(-240, -110)], fillet: 54,
      baseSurface: SurfaceType.asphalt,
      zones: <SurfaceZone>[SurfaceZone(startFraction: 0.5, endFraction: 0.6, surface: SurfaceType.dirt)],
      scenery: <String>['peaks', 'pines', 'guardrails'],
    ),
  ];

  static List<Track>? _cache;

  /// All 28 tracks: 16 Then (or Today) tracks, then the 12 Now variants.
  static List<Track> get all => _cache ??= <Track>[for (final String id in TrackIds.all) byId(id)!];

  static final Map<String, Track> _byId = <String, Track>{};

  /// The track with [id], or null. Only the track asked for is built, so the
  /// first race does not wait for the other 27.
  static Track? byId(String id) {
    final Track? known = _byId[id];
    if (known != null) return known;
    for (int i = 0; i < specs.length; i++) {
      final TrackSpec s = specs[i];
      final Track? built = s.id == id
          ? _build(s, TrackVariant.then)
          : (i < 12 && TrackIds.nowVariantOf(s.id) == id ? _build(s, TrackVariant.now) : null);
      if (built != null) return _byId[id] = built;
    }
    return null;
  }

  /// The Journey set (tracks 1 to 16, Then versions).
  static List<Track> get journey => all.take(16).toList();

  static Track _build(TrackSpec s, TrackVariant variant) {
    final bool now = variant == TrackVariant.now;
    final List<Vec2> points = <Vec2>[];
    final List<double> widths = <double>[];
    final List<Vec2>? anchors = s.anchors;
    if (anchors != null) {
      final double? fillet = s.fillet;
      // Rounded-polygon tracks start halfway along their first straight, so the
      // grid and the start line are never in a bend.
      final List<Vec2> rounded = fillet == null
          ? TrackOutline.chaikin(anchors, 4)
          : TrackOutline.fillet(<Vec2>[
              Vec2((anchors[0].x + anchors[1].x) / 2, (anchors[0].y + anchors[1].y) / 2),
              ...anchors.sublist(1),
              anchors[0],
            ], fillet);
      points.addAll(TrackOutline.resample(rounded, pointCount));
    }
    for (int i = 0; i < pointCount; i++) {
      final double a = 2 * math.pi * i / pointCount;
      if (anchors == null) {
        double r = 1;
        for (final Harmonic h in s.harmonics) {
          r += h.amplitude * math.cos(h.k * a + h.phase);
        }
        points.add(Vec2(s.radiusX * r * math.cos(a), s.radiusY * r * math.sin(a)));
      }
      final double wobble = 1 + s.widthWobble * math.cos(2 * a + s.number);
      widths.add(s.width * (now ? 1.1 : 1) * wobble);
    }
    final SurfaceType base = now ? SurfaceType.asphalt : s.baseSurface;
    final List<SurfaceZone> zones = now ? const <SurfaceZone>[] : s.zones;
    final String id = now ? TrackIds.nowVariantOf(s.id) : s.id;
    final List<String> scenery = now
        ? <String>[...s.scenery.where((String t) => t != 'dust_wall'), 'guardrails', 'lamps']
        : s.scenery;

    Track build(double par) => Track(
          id: id,
          number: s.number,
          era: Track.eraForNumber(s.number),
          variant: variant,
          centerline: points,
          widths: widths,
          checkpointFractions: const <double>[0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875],
          parLapSeconds: par,
          baseSurface: base,
          surfaceZones: zones,
          pursuit: s.pursuit && !now,
          sceneryTags: scenery,
        );

    final Track draft = build(60);
    final Vehicle reference = VehicleCatalog.journeyDefault(draft);
    final double par = ParEstimator.lapSeconds(draft, reference);
    return build(double.parse(par.toStringAsFixed(1)));
  }
}
