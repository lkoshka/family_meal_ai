import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Offline translations for interface copy and bundled recipe content.
class AppTranslations {
  AppTranslations._();

  static final AppTranslations instance = AppTranslations._();

  final Map<String, Map<String, String>> _translations = {
    'en': <String, String>{},
    'he': <String, String>{},
  };
  final Map<String, Map<String, String>> _foodNames = {
    'en': <String, String>{},
    'he': <String, String>{},
  };
  final Map<String, Map<String, String>> _reverseFoodNames = {
    'en': <String, String>{},
    'he': <String, String>{},
  };
  final Map<String, List<MapEntry<String, String>>> _substitutions = {
    'en': <MapEntry<String, String>>[],
    'he': <MapEntry<String, String>>[],
  };
  final Map<String, String> _cache = <String, String>{};
  bool _loaded = false;

  Future<void> load({AssetBundle? bundle}) async {
    final assets = bundle ?? rootBundle;
    for (final language in const ['en', 'he']) {
      final ui = await _loadMap(assets, 'assets/i18n/ui_$language.json');
      final recipes = await _loadMap(
        assets,
        'assets/i18n/recipes_$language.json',
      );
      final foods = await _loadMap(assets, 'assets/i18n/foods_$language.json');
      final phrases = await _loadMap(
        assets,
        'assets/i18n/phrases_$language.json',
      );
      _translations[language]!
        ..clear()
        ..addAll(ui)
        ..addAll(recipes)
        ..addAll(foods);
      _foodNames[language]!
        ..clear()
        ..addAll(foods);
      _reverseFoodNames[language]!
        ..clear()
        ..addEntries(
          foods.entries.map(
            (entry) => MapEntry(_normalize(entry.value), entry.key),
          ),
        );
      _substitutions[language]!
        ..clear()
        ..addAll(phrases.entries)
        ..sort((a, b) => b.key.length.compareTo(a.key.length));
    }
    _cache.clear();
    _loaded = true;
  }

  Future<Map<String, String>> _loadMap(AssetBundle bundle, String asset) async {
    final decoded = jsonDecode(await bundle.loadString(asset));
    if (decoded is! Map) {
      throw FormatException('Translation asset is not an object: $asset');
    }
    return decoded.map(
      (key, value) => MapEntry(key.toString(), value.toString()),
    );
  }

  static String of(BuildContext context, String source) {
    return instance.translate(source, Localizations.localeOf(context));
  }

  String translate(String source, Locale locale) {
    final language = locale.languageCode;
    if (language == 'ru' || source.isEmpty) return source;
    final map = _translations[language];
    if (map == null || map.isEmpty) return source;
    final cacheKey = '$language\u0000$source';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final exact = map[source];
    if (exact != null) {
      _cache[cacheKey] = exact;
      return exact;
    }

    final normalizedSource = _normalize(source);
    for (final entry in map.entries) {
      if (_normalize(entry.key) == normalizedSource) {
        _cache[cacheKey] = entry.value;
        return entry.value;
      }
    }

    var result = source;
    for (final entry in _substitutions[language]!) {
      if (result.contains(entry.key)) {
        result = result.replaceAll(entry.key, entry.value);
      }
    }
    _cache[cacheKey] = result;
    return result;
  }

  String localizedFoodName({
    required String name,
    String? nameEn,
    required Locale locale,
  }) {
    if (!_loaded) return name;
    switch (locale.languageCode) {
      case 'en':
        return nameEn?.trim().isNotEmpty == true
            ? nameEn!.trim()
            : _foodNames['en']![name] ?? translate(name, locale);
      case 'he':
        return _foodNames['he']![name] ??
            (nameEn?.trim().isNotEmpty == true ? nameEn!.trim() : name);
      default:
        return name;
    }
  }

  Iterable<String> get hebrewFoodNames => _foodNames['he']!.keys;

  List<String> matchingHebrewFoodNames(String query) {
    final normalized = _normalize(query);
    if (normalized.length < 2) return const [];

    final names = _reverseFoodNames['he']!;
    return {
      ?names[normalized],
      for (final entry in names.entries)
        if (entry.key.startsWith(normalized)) entry.value,
      for (final entry in names.entries)
        if (entry.key.contains(normalized)) entry.value,
    }.toList();
  }

  /// Converts a known translated food name back to the Russian canonical key.
  String canonicalFoodQuery(String query, Locale locale) {
    final reverse = _reverseFoodNames[locale.languageCode];
    if (reverse == null) return query;
    final normalized = _normalize(query);
    final exact = reverse[normalized];
    if (exact != null) return exact;
    final matches = reverse.entries
        .where((entry) => entry.key.contains(normalized))
        .map((entry) => entry.value)
        .toSet();
    return matches.length == 1 ? matches.single : query;
  }

  static String _normalize(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp('[׳’]'), "'")
      .replaceAll(RegExp(r'\s+'), ' ');
}

extension AppTranslationContext on BuildContext {
  String tr(String source) => AppTranslations.of(this, source);
}
