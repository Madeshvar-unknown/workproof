import 'package:intl/intl.dart';

/// Formats UTC timestamps together with the timezone offset that was active on
/// the device when the job photo was captured.
///
/// Every timestamp in the database is stored as UTC milliseconds; the offset is
/// stored next to it so a report printed weeks later still shows the wall-clock
/// time the contractor actually saw on site.
abstract final class DateFormatter {
  static final DateFormat _stampFormat = DateFormat('yyyy-MM-dd HH:mm');
  static final DateFormat _dateFormat = DateFormat('MMM d, y');
  static final DateFormat _timeFormat = DateFormat('h:mm a');
  static final DateFormat _clockFormat = DateFormat('HH:mm');
  static final DateFormat _fileFormat = DateFormat('yyyy-MM-dd');

  /// Device offset from UTC right now, in minutes (east of UTC is positive).
  static int currentOffsetMinutes() => DateTime.now().timeZoneOffset.inMinutes;

  /// `UTC+05:30`, `UTC-05:00`, `UTC+00:00`.
  static String offsetLabel(int offsetMinutes) {
    final sign = offsetMinutes < 0 ? '-' : '+';
    final abs = offsetMinutes.abs();
    final hours = (abs ~/ 60).toString().padLeft(2, '0');
    final minutes = (abs % 60).toString().padLeft(2, '0');
    return 'UTC$sign$hours:$minutes';
  }

  /// `2026-10-24 14:32 (UTC-05:00)` — the exact line burned into stamped photos.
  static String stampLine(DateTime utc, int offsetMinutes) =>
      '${_stampFormat.format(_wallClock(utc, offsetMinutes))} '
      '(${offsetLabel(offsetMinutes)})';

  /// `2026-10-24 14:32 UTC` — signing time, which is stored without a device
  /// offset, so the report labels it explicitly as UTC.
  static String utcStamp(DateTime utc) =>
      '${_stampFormat.format(utc.toUtc())} UTC';

  /// `2026-10-24 14:32`
  static String dateTime(DateTime utc, int offsetMinutes) =>
      _stampFormat.format(_wallClock(utc, offsetMinutes));

  /// `14:32` — caption under a photo thumbnail, where a full date would not fit.
  static String clockTime(DateTime utc, int offsetMinutes) =>
      _clockFormat.format(_wallClock(utc, offsetMinutes));

  /// `Oct 24, 2026 · 2:32 PM`
  static String friendlyDateTime(DateTime utc, int offsetMinutes) {
    final wall = _wallClock(utc, offsetMinutes);
    return '${_dateFormat.format(wall)} · ${_timeFormat.format(wall)}';
  }

  /// `Oct 24, 2026`
  static String date(DateTime utc, int offsetMinutes) =>
      _dateFormat.format(_wallClock(utc, offsetMinutes));

  /// Compact activity label for job cards: `Just now`, `12m ago`, `3h ago`,
  /// `Yesterday`, `Oct 24`.
  static String relative(DateTime utc, {DateTime? now}) {
    final reference = (now ?? DateTime.now()).toUtc();
    final delta = reference.difference(utc.toUtc());
    if (delta.isNegative || delta.inMinutes < 1) return 'Just now';
    if (delta.inMinutes < 60) return '${delta.inMinutes}m ago';
    if (delta.inHours < 24) return '${delta.inHours}h ago';
    if (delta.inDays == 1) return 'Yesterday';
    if (delta.inDays < 7) return '${delta.inDays}d ago';
    return _dateFormat.format(utc.toLocal());
  }

  /// `2026-10-24` — used in backup archive file names.
  static String fileDate(DateTime local) => _fileFormat.format(local);

  static DateTime _wallClock(DateTime utc, int offsetMinutes) =>
      utc.toUtc().add(Duration(minutes: offsetMinutes));
}
