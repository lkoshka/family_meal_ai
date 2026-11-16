import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores the user's language override. A null locale means "use the device".
class AppLocaleController extends ChangeNotifier {
  AppLocaleController._();

  static final AppLocaleController instance = AppLocaleController._();
  static const _preferenceKey = 'app_language';
  static const supportedLocales = <Locale>[
    Locale('ru'),
    Locale('he'),
    Locale('en'),
  ];

  Locale? _locale;

  Locale? get locale => _locale;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final code = preferences.getString(_preferenceKey);
    if (code != null &&
        supportedLocales.any((item) => item.languageCode == code)) {
      _locale = Locale(code);
    }
  }

  Future<void> setLocale(Locale? value) async {
    if (_locale?.languageCode == value?.languageCode) return;
    _locale = value;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    if (value == null) {
      await preferences.remove(_preferenceKey);
    } else {
      await preferences.setString(_preferenceKey, value.languageCode);
    }
  }

  static Locale resolve(Locale? deviceLocale, Iterable<Locale> supported) {
    final code = deviceLocale?.languageCode;
    for (final locale in supported) {
      if (locale.languageCode == code) return locale;
    }
    return const Locale('ru');
  }
}
