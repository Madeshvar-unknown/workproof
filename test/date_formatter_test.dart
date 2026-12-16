import 'package:flutter_test/flutter_test.dart';
import 'package:workproof/core/utils/date_formatter.dart';

void main() {
  group('DateFormatter', () {
    test('renders UTC offsets with a sign and minutes', () {
      expect(DateFormatter.offsetLabel(-300), 'UTC-05:00');
      expect(DateFormatter.offsetLabel(330), 'UTC+05:30');
      expect(DateFormatter.offsetLabel(0), 'UTC+00:00');
    });

    test('stamp line shows the wall clock seen on site', () {
      final utc = DateTime.utc(2026, 10, 24, 19, 32);
      expect(
        DateFormatter.stampLine(utc, -300),
        '2026-10-24 14:32 (UTC-05:00)',
      );
    });

    test('relative labels stay short for the job cards', () {
      final now = DateTime.utc(2026, 10, 24, 12);
      expect(
        DateFormatter.relative(
          now.subtract(const Duration(minutes: 30)),
          now: now,
        ),
        '30m ago',
      );
      expect(
        DateFormatter.relative(
          now.subtract(const Duration(hours: 5)),
          now: now,
        ),
        '5h ago',
      );
      expect(
        DateFormatter.relative(now.subtract(const Duration(days: 1)), now: now),
        'Yesterday',
      );
      expect(DateFormatter.relative(now, now: now), 'Just now');
    });
  });
}
