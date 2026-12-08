import 'package:bmstu_neo/constants/new_year_season.dart';
import 'package:bmstu_neo/widgets/home_hero_card.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('New Year season', () {
    test('Runs from December 1 to January 14', () {
      expect(NewYearSeason.isActive(DateTime(2026, 11, 30)), isFalse);
      expect(NewYearSeason.isActive(DateTime(2026, 12, 1)), isTrue);
      expect(NewYearSeason.isActive(DateTime(2027, 1, 14)), isTrue);
      expect(NewYearSeason.isActive(DateTime(2027, 1, 15)), isFalse);
    });

    test('Counts down to January 1 with Russian plurals', () {
      expect(NewYearSeason.countdownLabel(DateTime(2026, 12, 3, 23, 59)), 'До Нового года 29 дней');
      expect(NewYearSeason.countdownLabel(DateTime(2026, 12, 10)), 'До Нового года 22 дня');
      expect(NewYearSeason.countdownLabel(DateTime(2026, 12, 11)), 'До Нового года 21 день');
      expect(NewYearSeason.countdownLabel(DateTime(2026, 12, 31)), 'Завтра Новый год!');
      expect(NewYearSeason.countdownLabel(DateTime(2027, 1, 2)), isNull);
    });

    test('Festive greetings only in season and only when enabled', () {
      final dec = DateTime(2026, 12, 3, 14);
      expect(HomeGreetings.forTime(dec, '', festive: true), isNot(HomeGreetings.forTime(dec, '')));
      final oct = DateTime(2026, 10, 22, 14);
      expect(HomeGreetings.forTime(oct, '', festive: true), HomeGreetings.forTime(oct, ''));
      expect(HomeGreetings.forTime(DateTime(2026, 12, 31, 20), '', festive: true), startsWith('С наступающим'));
      expect(HomeGreetings.forTime(DateTime(2027, 1, 1, 1), '', festive: true), matches(RegExp('^С (Новым годом|праздниками)')));
    });
  });
}
