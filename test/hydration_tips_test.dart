import 'package:flutter_test/flutter_test.dart';
import 'package:water_reminder/data/hydration_tips.dart';

void main() {
  group('tips content', () {
    test('has a healthy number of tips', () {
      expect(HydrationTips.tips.length, greaterThanOrEqualTo(20));
    });

    test('every tip is non-empty', () {
      for (final tip in HydrationTips.tips) {
        expect(tip.trim(), isNotEmpty);
      }
    });

    test('no duplicates, so reminders always differ', () {
      expect(HydrationTips.tips.toSet().length, HydrationTips.tips.length);
    });

    test('tips stay short enough to read in a notification', () {
      for (final tip in HydrationTips.tips) {
        expect(tip.length, lessThanOrEqualTo(110), reason: tip);
      }
    });
  });

  group('tipAt', () {
    test('returns tips in order', () {
      expect(HydrationTips.tipAt(0), HydrationTips.tips.first);
      expect(HydrationTips.tipAt(3), HydrationTips.tips[3]);
    });

    test('wraps around the end of the list', () {
      final length = HydrationTips.tips.length;
      expect(HydrationTips.tipAt(length), HydrationTips.tips.first);
      expect(HydrationTips.tipAt(length + 2), HydrationTips.tips[2]);
    });

    test('consecutive indexes never repeat a tip', () {
      final length = HydrationTips.tips.length;
      for (var i = 0; i < length * 2; i++) {
        expect(HydrationTips.tipAt(i), isNot(HydrationTips.tipAt(i + 1)));
      }
    });

    test('a full cycle covers every tip exactly once', () {
      final seen = <String>{};
      for (var i = 0; i < HydrationTips.tips.length; i++) {
        seen.add(HydrationTips.tipAt(i));
      }
      expect(seen.length, HydrationTips.tips.length);
    });
  });
}
