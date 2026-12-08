import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';

/// Interface language picked in settings. The saved choice is read before the
/// app starts (see main), so this only switches it at runtime.
class LanguageProvider with ChangeNotifier, WidgetsBindingObserver {
  LanguageProvider() {
    WidgetsBinding.instance.addObserver(this);
  }

  AppLanguage get language => L10n.choice;
  Locale get locale => L10n.locale;

  Future<void> setLanguage(AppLanguage language) async {
    if (language == L10n.choice) return;
    _applyAndRebuild(language);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(L10n.prefsKey, language.name);
    } catch (e) {
      debugPrint('[LanguageProvider] Language not saved: $e');
    }
  }

  /// "As in the system" follows the phone when its language changes.
  @override
  void didChangeLocales(List<Locale>? locales) {
    if (L10n.choice == AppLanguage.system) _applyAndRebuild(AppLanguage.system);
  }

  void _applyAndRebuild(AppLanguage language) {
    final wasEnglish = L10n.isEnglish;
    L10n.apply(language);
    notifyListeners();
    if (wasEnglish != L10n.isEnglish) _rebuildAll();
  }

  /// Texts come from [tr], which widgets don't subscribe to, so every element is
  /// rebuilt once; screens, scroll positions and the navigation stack stay as they were.
  static void _rebuildAll() {
    void visit(Element element) {
      element.markNeedsBuild();
      element.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
