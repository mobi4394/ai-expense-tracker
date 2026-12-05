import 'package:intl/intl.dart';

/// Supported time windows for Analytics and Reports.
enum AnalyticsDateFilter {
  thisWeek,
  thisMonth,
  previousMonth,
  thisYear,
  custom,
}

extension AnalyticsDateFilterLabel on AnalyticsDateFilter {
  String get label {
    switch (this) {
      case AnalyticsDateFilter.thisWeek:
        return 'This Week';
      case AnalyticsDateFilter.thisMonth:
        return 'This Month';
      case AnalyticsDateFilter.previousMonth:
        return 'Previous Month';
      case AnalyticsDateFilter.thisYear:
        return 'This Year';
      case AnalyticsDateFilter.custom:
        return 'Custom';
    }
  }
}

/// Date range pair (inclusive start at 00:00:00, inclusive end at 23:59:59.999).
class DateWindow {
  const DateWindow({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  bool contains(DateTime date) {
    return !date.isBefore(start) && !date.isAfter(end);
  }
}

/// Centralized date formatting and range calculation helpers.
class DateHelpers {
  DateHelpers._();

  static final DateFormat _monthKeyFormat = DateFormat('yyyy-MM');
  static final DateFormat _monthLabelFormat = DateFormat('MMMM yyyy');
  static final DateFormat _shortMonthFormat = DateFormat('MMM');
  static final DateFormat _shortDateFormat = DateFormat('MMM d, yyyy');
  static final DateFormat _dateTimeFormat = DateFormat('MMM d, yyyy • h:mm a');
  static final DateFormat _dayMonthFormat = DateFormat('d MMM');
  static final DateFormat _weekdayShortFormat = DateFormat('EEE');

  /// Returns a month storage key like `2026-11`.
  static String toMonthKey(DateTime date) => _monthKeyFormat.format(date);

  /// Parses a `YYYY-MM` month key into the first day of that month.
  static DateTime fromMonthKey(String monthKey) {
    final parts = monthKey.split('-');
    if (parts.length != 2) {
      final now = DateTime.now();
      return DateTime(now.year, now.month, 1);
    }
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    return DateTime(year, month, 1);
  }

  /// Shifts a `YYYY-MM` key by [monthDelta] months (e.g. -1 for previous month).
  static String shiftMonthKey(String monthKey, int monthDelta) {
    final base = fromMonthKey(monthKey);
    final shifted = DateTime(base.year, base.month + monthDelta, 1);
    return toMonthKey(shifted);
  }

  static String formatMonthLabel(String monthKey) {
    return _monthLabelFormat.format(fromMonthKey(monthKey));
  }

  static String formatShortMonth(DateTime date) => _shortMonthFormat.format(date);

  static String formatDate(DateTime date) => _shortDateFormat.format(date);

  static String formatDateTime(DateTime date) => _dateTimeFormat.format(date);

  static String formatDayMonth(DateTime date) => _dayMonthFormat.format(date);

  static String formatWeekdayShort(DateTime date) => _weekdayShortFormat.format(date);

  /// Friendly header label for grouped transaction lists.
  static String formatRelativeDay(DateTime date, {DateTime? reference}) {
    final now = reference ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;

    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff == -1) return 'Tomorrow';
    return _shortDateFormat.format(date);
  }

  /// Returns an inclusive start/end range for [filter].
  static DateWindow windowForFilter(
    AnalyticsDateFilter filter, {
    DateTime? now,
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final ref = now ?? DateTime.now();
    final todayEnd = DateTime(ref.year, ref.month, ref.day, 23, 59, 59, 999);

    switch (filter) {
      case AnalyticsDateFilter.thisWeek:
        // Start of week on Monday.
        final monday = ref.subtract(Duration(days: ref.weekday - 1));
        final start = DateTime(monday.year, monday.month, monday.day);
        final sunday = start.add(const Duration(days: 6));
        final end = DateTime(sunday.year, sunday.month, sunday.day, 23, 59, 59, 999);
        return DateWindow(start: start, end: end);

      case AnalyticsDateFilter.thisMonth:
        final start = DateTime(ref.year, ref.month, 1);
        final end = DateTime(ref.year, ref.month + 1, 0, 23, 59, 59, 999);
        return DateWindow(start: start, end: end);

      case AnalyticsDateFilter.previousMonth:
        final start = DateTime(ref.year, ref.month - 1, 1);
        final end = DateTime(ref.year, ref.month, 0, 23, 59, 59, 999);
        return DateWindow(start: start, end: end);

      case AnalyticsDateFilter.thisYear:
        final start = DateTime(ref.year, 1, 1);
        final end = DateTime(ref.year, 12, 31, 23, 59, 59, 999);
        return DateWindow(start: start, end: end);

      case AnalyticsDateFilter.custom:
        final s = customStart ?? DateTime(ref.year, ref.month, 1);
        final e = customEnd ?? todayEnd;
        final normalizedStart = DateTime(s.year, s.month, s.day);
        final normalizedEnd = DateTime(e.year, e.month, e.day, 23, 59, 59, 999);
        if (normalizedEnd.isBefore(normalizedStart)) {
          return DateWindow(
            start: DateTime(normalizedEnd.year, normalizedEnd.month, normalizedEnd.day),
            end: DateTime(
              normalizedStart.year,
              normalizedStart.month,
              normalizedStart.day,
              23,
              59,
              59,
              999,
            ),
          );
        }
        return DateWindow(start: normalizedStart, end: normalizedEnd);
    }
  }

  /// Returns the last [count] month start dates in chronological order, ending at [reference].
  static List<DateTime> recentMonths(int count, {DateTime? reference}) {
    final ref = reference ?? DateTime.now();
    return List.generate(count, (index) {
      final offset = -(count - 1 - index);
      return DateTime(ref.year, ref.month + offset, 1);
    });
  }

  /// Total calendar days in the given month.
  static int daysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }
}
