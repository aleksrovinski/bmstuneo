import 'package:bmstu_neo/l10n/l10n.dart';
import 'package:bmstu_neo/l10n/strings_en.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => L10n.apply(AppLanguage.ru));

  test('Russian is the text itself, English comes from the table', () {
    L10n.apply(AppLanguage.ru);
    expect(tr('Расписание'), 'Расписание');
    expect(tr('Подгруппа {0}', [2]), 'Подгруппа 2');

    L10n.apply(AppLanguage.en);
    expect(tr('Расписание'), 'Schedule');
    expect(tr('Подгруппа {0}', [2]), 'Subgroup 2');
    // Not in the table: shown in Russian rather than blank
    expect(tr('Строка без перевода'), 'Строка без перевода');
  });

  test('plural picks the Russian form and the English singular/plural', () {
    String days(int n) => plural(n, 'день', 'дня', 'дней', en: 'day', enMany: 'days');
    L10n.apply(AppLanguage.ru);
    expect([1, 2, 5, 11, 12, 21, 22, 25, 111].map(days).toList(),
        ['день', 'дня', 'дней', 'дней', 'дней', 'день', 'дня', 'дней', 'дней']);
    L10n.apply(AppLanguage.en);
    expect([1, 2, 21].map(days).toList(), ['day', 'days', 'days']);
  });

  test('system language: Russian-speaking phones keep Russian, others get English', () {
    L10n.apply(AppLanguage.system, systemLocale: const Locale('ru'));
    expect(L10n.isEnglish, isFalse);
    L10n.apply(AppLanguage.system, systemLocale: const Locale('kk'));
    expect(L10n.isEnglish, isFalse);
    L10n.apply(AppLanguage.system, systemLocale: const Locale('en'));
    expect(L10n.isEnglish, isTrue);
    L10n.apply(AppLanguage.system, systemLocale: const Locale('zh'));
    expect(L10n.isEnglish, isTrue);
  });

  test('every translation keeps the placeholders of its Russian text', () {
    final placeholder = RegExp(r'\{\d+\}');
    for (final entry in stringsEn.entries) {
      final ru = placeholder.allMatches(entry.key).map((m) => m[0]).toSet();
      final en = placeholder.allMatches(entry.value).map((m) => m[0]).toSet();
      expect(en, ru, reason: entry.key);
      expect(entry.value.trim(), isNotEmpty, reason: entry.key);
      // Pieces glued to other text keep their spaces: ' и ' -> ' and '
      expect(entry.value.startsWith(' '), entry.key.startsWith(' '), reason: entry.key);
      expect(entry.value.endsWith(' '), entry.key.endsWith(' '), reason: entry.key);
    }
  });
}
