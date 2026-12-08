import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'strings_en.dart';

/// The language picked in settings; [system] follows the phone.
enum AppLanguage {
  system,
  ru,
  en;

  /// Shown in the language picker, each in its own language.
  String get title => switch (this) {
        AppLanguage.system => tr('Системный'),
        AppLanguage.ru => 'Русский',
        AppLanguage.en => 'English',
      };
}

/// Interface language of the app.
///
/// Strings are written in Russian right in the code and wrapped in [tr]; the
/// Russian text is the key into the English table ([stringsEn]). A string
/// missing from the table falls back to Russian, so nothing ever shows blank.
class L10n {
  L10n._();

  static const prefsKey = 'bmstu_pref_language_v1';

  static bool _english = false;
  static AppLanguage _choice = AppLanguage.system;

  /// What the student picked in settings.
  static AppLanguage get choice => _choice;

  /// Whether the interface is in English right now.
  static bool get isEnglish => _english;

  /// Language code for MaterialApp, date pickers and system dialogs.
  static String get code => _english ? 'en' : 'ru';
  static Locale get locale => Locale(code);

  /// Resolves the effective language of [choice] (the phone's for [AppLanguage.system]).
  static void apply(AppLanguage choice, {Locale? systemLocale}) {
    _choice = choice;
    _english = switch (choice) {
      AppLanguage.ru => false,
      AppLanguage.en => true,
      AppLanguage.system => _systemPrefersEnglish(systemLocale),
    };
  }

  static bool _systemPrefersEnglish(Locale? systemLocale) {
    final locales = systemLocale != null ? [systemLocale] : PlatformDispatcher.instance.locales;
    // Russian-speaking phones (and those of neighbouring languages most students read
    // Russian in) keep Russian; everyone else gets English.
    const russianFirst = {'ru', 'be', 'uk', 'kk', 'ky', 'uz', 'tg', 'hy', 'az', 'tt', 'ba'};
    for (final l in locales) {
      if (russianFirst.contains(l.languageCode)) return false;
      if (l.languageCode == 'en') return true;
    }
    return locales.isNotEmpty;
  }

  /// Reads the saved choice and applies it. Used at start-up and in background
  /// isolates (notifications, widget) that have no app tree.
  static Future<AppLanguage> load() async {
    var choice = AppLanguage.system;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(prefsKey);
      choice = AppLanguage.values.firstWhere((l) => l.name == saved, orElse: () => AppLanguage.system);
    } catch (e) {
      debugPrint('[L10n] Language not loaded: $e');
    }
    apply(choice);
    return choice;
  }

  @visibleForTesting
  static void setEnglishForTest(bool value) => _english = value;
}

/// The interface text for [ru]: itself in Russian, its translation in English.
/// `{0}`, `{1}`… in the text are replaced by [args] in order. [context] tells
/// apart the same Russian text meaning different things in English: it looks up
/// `'текст|context'` first.
String tr(String ru, [List<Object?> args = const [], String? context]) {
  var text = !L10n._english
      ? ru
      : (context != null ? stringsEn['$ru|$context'] : null) ?? stringsEn[ru] ?? ru;
  for (var i = 0; i < args.length; i++) {
    text = text.replaceAll('{$i}', '${args[i]}');
  }
  return text;
}

/// A text that came from LKS (a status, "Семестр 3"): translated when it is one
/// of the known values, otherwise shown as LKS sent it.
String trData(String text) {
  if (!L10n._english) return text;
  final known = stringsEn[text];
  if (known != null) return known;
  final semester = RegExp(r'^Семестр (\d+)$').firstMatch(text);
  if (semester != null) return tr('Семестр {0}', [semester[1]]);
  return text;
}

/// A count with its noun: Russian has three forms (1 день, 2 дня, 5 дней),
/// English two (1 day, 2 days).
String plural(num n, String one, String few, String many, {required String en, required String enMany}) {
  if (L10n._english) return n == 1 ? en : enMany;
  final abs = n.abs().toInt();
  final mod10 = abs % 10;
  final mod100 = abs % 100;
  if (mod10 == 1 && mod100 != 11) return one;
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return few;
  return many;
}
