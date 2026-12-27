/// Locked decision **E-04 (Expiry Dates & FEFO)**:
/// - Month/year granularity (`YYYY-MM`), interpreted as the last calendar day
///   of that month.
/// - Non-blocking warning badge at checkout for items expiring within 30 days
///   or already expired.
/// - In Owner Mode, checkout proceeds with an automatic audit note rather than
///   a secondary PIN prompt.
enum ExpiryStatus { none, ok, expiringSoon, expired }

class ExpiryEvaluation {
  final ExpiryStatus status;
  final String? yearMonth;
  final String? lastDayIso;
  final int? daysRemaining;

  const ExpiryEvaluation({
    required this.status,
    this.yearMonth,
    this.lastDayIso,
    this.daysRemaining,
  });

  bool get needsWarning =>
      status == ExpiryStatus.expiringSoon || status == ExpiryStatus.expired;
}

/// Parses `YYYY-MM` into the last calendar day of that month (`DateTime.utc`).
/// Throws [FormatException] if [yearMonth] is not a valid `YYYY-MM` string.
DateTime parseMonthYearLastDay(String yearMonth) {
  final match = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$').firstMatch(yearMonth.trim());
  if (match == null) {
    throw const FormatException('Use YYYY-MM month/year expiry format');
  }
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  // Day 0 of next month yields the exact last day of `month` (handles leap years).
  return DateTime.utc(year, month + 1, 0);
}

/// Evaluates an optional `YYYY-MM` expiry against [checkoutDateIso] (`YYYY-MM-DD`).
ExpiryEvaluation evaluateMonthYearExpiry(
  String? yearMonth,
  String checkoutDateIso,
) {
  final trimmed = yearMonth?.trim() ?? '';
  if (trimmed.isEmpty) {
    return const ExpiryEvaluation(status: ExpiryStatus.none);
  }
  final lastDay = parseMonthYearLastDay(trimmed);
  final checkout = DateTime.tryParse('${checkoutDateIso.trim()}T00:00:00Z');
  if (checkout == null) {
    throw const FormatException('Valid YYYY-MM-DD checkout date required');
  }
  final days = lastDay.difference(checkout).inDays;
  final lastDayIso = lastDay.toIso8601String().substring(0, 10);
  if (days < 0) {
    return ExpiryEvaluation(
      status: ExpiryStatus.expired,
      yearMonth: trimmed,
      lastDayIso: lastDayIso,
      daysRemaining: days,
    );
  }
  if (days <= 30) {
    return ExpiryEvaluation(
      status: ExpiryStatus.expiringSoon,
      yearMonth: trimmed,
      lastDayIso: lastDayIso,
      daysRemaining: days,
    );
  }
  return ExpiryEvaluation(
    status: ExpiryStatus.ok,
    yearMonth: trimmed,
    lastDayIso: lastDayIso,
    daysRemaining: days,
  );
}
