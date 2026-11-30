import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/core/logic/race_score.dart';
import 'package:ruach/core/logic/star_rules.dart';

void main() {
  group('RaceScore', () {
    test('place points fall from first to sixth and a non-finisher gets none', () {
      expect(RaceScore.forPlace(1, finished: true), 500);
      expect(RaceScore.forPlace(3, finished: true), 300);
      expect(RaceScore.forPlace(6, finished: true), 50);
      expect(RaceScore.forPlace(7, finished: true), 0);
      expect(RaceScore.forPlace(1, finished: false), 0);
    });

    test('drops and full lines add up with the place', () {
      expect(RaceScore.forDrops(18), 180);
      expect(RaceScore.forLines(4), 80);
      expect(RaceScore.total(position: 2, finished: true, drops: 18, fullLines: 4), 400 + 180 + 80);
    });

    test('seventy percent of the drops earns the star', () {
      expect(RaceScore.earnsStar(19, 27), isTrue);
      expect(RaceScore.earnsStar(18, 27), isFalse);
      expect(RaceScore.earnsStar(0, 0), isFalse);
    });
  });

  group('StarRules.withDrops', () {
    test('adds one star up to three and never to a race with none', () {
      expect(StarRules.withDrops(1, drops: 20, total: 27), 2);
      expect(StarRules.withDrops(2, drops: 20, total: 27), 3);
      expect(StarRules.withDrops(3, drops: 27, total: 27), 3);
      expect(StarRules.withDrops(0, drops: 27, total: 27), 0);
      expect(StarRules.withDrops(1, drops: 5, total: 27), 1);
    });
  });
}
