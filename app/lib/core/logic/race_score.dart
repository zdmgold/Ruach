import 'package:ruach/core/models/race_result.dart';

/// Points for a race: the finishing place, the golden drops the player took,
/// and a bonus for every full line of three drops.
abstract final class RaceScore {
  /// Points for one golden drop.
  static const int perDrop = 10;

  /// Extra points for taking all three drops of a line.
  static const int perFullLine = 20;

  /// Points for finishing 1st to 6th; a car that did not finish gets none.
  static const List<int> placePoints = <int>[500, 400, 300, 200, 100, 50];

  /// The share of the drops that earns an extra star.
  static const double starShare = 0.7;

  static int forPlace(int position, {required bool finished}) {
    if (!finished || position < 1) return 0;
    final int i = position - 1;
    return i < placePoints.length ? placePoints[i] : 0;
  }

  static int forDrops(int drops, {int multiplier = 1}) => drops * perDrop * multiplier;

  static int forLines(int fullLines, {int multiplier = 1}) => fullLines * perFullLine * multiplier;

  static int total({
    required int position,
    required bool finished,
    required int drops,
    required int fullLines,
    int multiplier = 1,
  }) =>
      forPlace(position, finished: finished) +
      forDrops(drops, multiplier: multiplier) +
      forLines(fullLines, multiplier: multiplier);

  /// The points of a finished race; [showPlace] is false in modes where the
  /// finishing place gives none.
  static int ofResult(RaceResult r, {bool showPlace = true}) =>
      (showPlace ? forPlace(r.player.position, finished: r.player.finished) : 0) +
      forDrops(r.dropsTaken, multiplier: r.pointsMultiplier) +
      forLines(r.fullLines, multiplier: r.pointsMultiplier);

  /// Whether [drops] of [total] are enough for the extra star.
  static bool earnsStar(int drops, int total) => total > 0 && drops / total >= starShare;
}
