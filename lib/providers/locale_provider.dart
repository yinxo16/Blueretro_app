import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';

/// Gestiona el idioma activo de la aplicación (Automático / Español / English)
/// con persistencia en `SharedPreferences`.
class LocaleProvider extends ChangeNotifier {
  LocaleProvider() {
    _load();
  }

  static const String _prefKey = 'blueretro_app_language_v1';

  AppLanguage _language = AppLanguage.system;

  AppLanguage get language => _language;

  AppStrings get strings => AppStrings.current;

  Locale? get locale {
    switch (_language) {
      case AppLanguage.system:
        return null;
      case AppLanguage.es:
        return const Locale('es');
      case AppLanguage.en:
        return const Locale('en');
    }
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'es') {
        _language = AppLanguage.es;
      } else if (saved == 'en') {
        _language = AppLanguage.en;
      } else {
        _language = AppLanguage.system;
      }
      AppStrings.setActiveLocale(locale);
      notifyListeners();
    } catch (_) {
      AppStrings.setActiveLocale(null);
    }
  }

  Future<void> setLanguage(AppLanguage next) async {
    if (_language == next) return;
    _language = next;
    AppStrings.setActiveLocale(locale);
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, next.name);
    } catch (_) {}
  }
}
