import '../l10n/l10n.dart';
/// New Year season: from December 1 to the Old New Year (January 14).
///
/// Dates are Moscow wall-clock dates (see `MoscowTime.now()`), so the season
/// starts and ends together with the BMSTU calendar wherever the phone is.
class NewYearSeason {
  /// Whether [now] falls into the festive period.
  static bool isActive(DateTime now) =>
      now.month == DateTime.december || (now.month == DateTime.january && now.day <= 14);

  /// Whole days left until January 1 (0 on New Year's Day itself), or null
  /// outside December: in January the countdown is over.
  static int? daysUntilNewYear(DateTime now) {
    if (now.month != DateTime.december) return null;
    final today = DateTime.utc(now.year, now.month, now.day);
    final newYear = DateTime.utc(now.year + 1, 1, 1);
    return newYear.difference(today).inDays;
  }

  /// "До Нового года 5 дней", "Завтра Новый год!" and so on.
  static String? countdownLabel(DateTime now) {
    final days = daysUntilNewYear(now);
    if (days == null) return null;
    if (days <= 1) return tr('Завтра Новый год!');
    return tr('До Нового года {0} {1}', [days, _daysWord(days)]);
  }

  static String _daysWord(int n) => plural(n, 'день', 'дня', 'дней', en: 'day', enMany: 'days');
}
