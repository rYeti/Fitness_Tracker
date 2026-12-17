import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prefsKey = 'app_locale';

/// The app's language with the device's region for that language: an en-GB
/// phone resolves to `en_GB`, a de-AT one to `de_AT`.
///
/// `supportedLocales` lists languages only, and Flutter's own resolution
/// hands back the supported entry, so every English phone became plain `en`,
/// which Material reads as American English: the date picker started weeks on
/// Sunday, its header read "Sat, Jan 1", and its typed input refused
/// "14/03/1957" on a British phone (#246). Nothing failed, because `en` *is*
/// supported; it is just not what the device asked for.
///
/// The region comes from the device's own locale list, so a language picked
/// in Settings (stored as a bare language code) still gets it.
Locale resolveAppLocale(List<Locale>? preferred, Iterable<Locale> supported) {
  final languages = supported.map((l) => l.languageCode).toSet();
  final language = [
    ...?preferred,
    supported.first,
  ].map((l) => l.languageCode).firstWhere(languages.contains);
  final region = WidgetsBinding.instance.platformDispatcher.locales
      .where((l) => l.languageCode == language)
      .firstOrNull
      ?.countryCode;
  return Locale(language, region);
}

class LocaleProvider with ChangeNotifier {
  Locale? _locale;

  Locale? get locale => _locale;

  LocaleProvider({Locale? initialLocale}) : _locale = initialLocale;

  Future<void> setLocale(Locale? locale) async {
    _locale = locale;
    final prefs = await SharedPreferences.getInstance();
    if (locale == null) {
      await prefs.remove(_prefsKey);
    } else {
      await prefs.setString(_prefsKey, locale.languageCode);
    }
    notifyListeners();
  }
}
