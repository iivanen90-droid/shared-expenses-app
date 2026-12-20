enum InsightsPeriodMode { month, year, all, custom }

final class GroupInsightsPeriod {
  const GroupInsightsPeriod._(this.mode, this.start, this.end);

  factory GroupInsightsPeriod.month(DateTime date) {
    final start = DateTime.utc(date.year, date.month);
    final end = DateTime.utc(date.year, date.month + 1, 0);
    return GroupInsightsPeriod._(InsightsPeriodMode.month, start, end);
  }

  factory GroupInsightsPeriod.year(DateTime date) {
    final start = DateTime.utc(date.year);
    final end = DateTime.utc(date.year, 12, 31);
    return GroupInsightsPeriod._(InsightsPeriodMode.year, start, end);
  }

  const GroupInsightsPeriod.all() : this._(InsightsPeriodMode.all, null, null);

  factory GroupInsightsPeriod.custom(DateTime start, DateTime end) {
    final first = _day(start);
    final last = _day(end);
    if (last.isBefore(first)) throw ArgumentError('Invalid date range');
    return GroupInsightsPeriod._(InsightsPeriodMode.custom, first, last);
  }

  final InsightsPeriodMode mode;
  final DateTime? start;
  final DateTime? end;

  bool get canNavigate {
    if (mode == InsightsPeriodMode.month) return true;

    return mode == InsightsPeriodMode.year;
  }

  GroupInsightsPeriod move(int offset) {
    final date = start;
    if (date == null) return this;
    if (mode == InsightsPeriodMode.month) {
      final nextMonth = DateTime.utc(date.year, date.month + offset);
      return GroupInsightsPeriod.month(nextMonth);
    }

    if (mode == InsightsPeriodMode.year) {
      final nextYear = DateTime.utc(date.year + offset);
      return GroupInsightsPeriod.year(nextYear);
    }
    return this;
  }

  bool contains(DateTime date) {
    final first = start;
    final last = end;
    if (first == null || last == null) return true;

    final day = _day(date);

    if (day.isBefore(first)) return false;

    return !day.isAfter(last);
  }

  static DateTime _day(DateTime date) => DateTime.utc(date.year, date.month, date.day);
}
