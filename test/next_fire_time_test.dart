import 'package:flutter_test/flutter_test.dart';
import 'package:water_reminder/util/next_fire_time.dart';

void main() {
  group('clampInterval', () {
    test('allows a one minute interval', () {
      expect(clampInterval(1), 1);
    });

    test('clamps below minimum', () {
      expect(clampInterval(0), 1);
      expect(clampInterval(-5), 1);
    });

    test('clamps above maximum', () {
      expect(clampInterval(5000), 1440);
    });

    test('keeps valid values', () {
      expect(clampInterval(45), 45);
      expect(clampInterval(720), 720);
    });
  });

  group('formatInterval', () {
    test('formats minutes', () {
      expect(formatInterval(1), '1 min');
      expect(formatInterval(45), '45 min');
    });

    test('formats whole hours', () {
      expect(formatInterval(120), '2 h');
    });

    test('formats hours and minutes', () {
      expect(formatInterval(90), '1 h 30 min');
    });
  });

  group('computeNextFireTime', () {
    test('adds interval minutes', () {
      final from = DateTime(2026, 8, 10, 10, 0);
      final next = computeNextFireTime(from: from, intervalMinutes: 60);
      expect(next, DateTime(2026, 8, 10, 11, 0));
    });

    test('handles day rollover', () {
      final from = DateTime(2026, 8, 10, 23, 30);
      final next = computeNextFireTime(from: from, intervalMinutes: 45);
      expect(next, DateTime(2026, 8, 11, 0, 15));
    });
  });

  group('computeNextFireFromEnabled', () {
    test('returns first future slot', () {
      final enabledAt = DateTime(2026, 8, 10, 10, 0);
      final now = DateTime(2026, 8, 10, 10, 30);
      final next = computeNextFireFromEnabled(
        enabledAt: enabledAt,
        intervalMinutes: 30,
        now: now,
      );
      expect(next, DateTime(2026, 8, 10, 11, 0));
    });

    test('skips past slots', () {
      final enabledAt = DateTime(2026, 8, 10, 9, 0);
      final now = DateTime(2026, 8, 10, 10, 5);
      final next = computeNextFireFromEnabled(
        enabledAt: enabledAt,
        intervalMinutes: 30,
        now: now,
      );
      expect(next, DateTime(2026, 8, 10, 10, 30));
    });
  });
}
