import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_localizations.dart';

class AppText {
  AppText._();

  static Locale? _chosen;

  static void setChosen(Locale? locale) => _chosen = locale;

  static Future<void> loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final code = prefs.getString('app_language');
      _chosen = (code == null || code == 'system') ? null : Locale(code);
    } catch (_) {
    }
  }

  static String get languageCode {
    final base = _chosen ?? PlatformDispatcher.instance.locale;
    for (final s in AppLocalizations.supportedLocales) {
      if (s.languageCode == base.languageCode) return s.languageCode;
    }
    return 'en';
  }

  static AppLocalizations get l {
    final base = _chosen ?? PlatformDispatcher.instance.locale;
    for (final s in AppLocalizations.supportedLocales) {
      if (s.languageCode == base.languageCode) {
        return lookupAppLocalizations(s);
      }
    }
    return lookupAppLocalizations(const Locale('en'));
  }
}