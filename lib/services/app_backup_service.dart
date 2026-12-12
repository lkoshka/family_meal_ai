import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';

class BackupPreview {
  const BackupPreview({
    required this.createdAt,
    required this.familyCount,
    required this.memberCount,
    required this.pantryProductCount,
    required this.familyNames,
  });

  final DateTime createdAt;
  final int familyCount;
  final int memberCount;
  final int pantryProductCount;
  final List<String> familyNames;
}

class AppBackupService {
  AppBackupService({AppDatabase? database})
    : _database = database ?? AppDatabase();

  static const format = 'family_meal_ai_backup';
  static const version = 1;
  static const lastFamilyPreferenceKey = 'last_opened_family_v1';

  final AppDatabase _database;

  Future<String> createBackup() async {
    final families = await _database.select(_database.families).get();
    final members = await _database.select(_database.familyMembers).get();
    final pantry = await _database.select(_database.pantryProducts).get();
    final preferences = await SharedPreferences.getInstance();
    final preferenceValues = <String, Object?>{};

    for (final key in preferences.getKeys()) {
      if (_isUserDataPreference(key)) {
        preferenceValues[key] = preferences.get(key);
      }
    }

    return const JsonEncoder.withIndent('  ').convert({
      'format': format,
      'version': version,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'databaseSchemaVersion': _database.schemaVersion,
      'families': [
        for (final family in families)
          {
            'id': family.id,
            'name': family.name,
            'createdAt': family.createdAt.toIso8601String(),
          },
      ],
      'familyMembers': [
        for (final member in members)
          {
            'id': member.id,
            'familyId': member.familyId,
            'name': member.name,
            'birthDate': member.birthDate?.toIso8601String(),
            'gender': member.gender,
            'heightCm': member.heightCm,
            'weightKg': member.weightKg,
            'goal': member.goal,
            'activity': member.activity,
            'dietType': member.dietType,
            'allergies': member.allergies,
            'intolerances': member.intolerances,
            'dislikedFoods': member.dislikedFoods,
            'likedFoods': member.likedFoods,
            'preferences': member.preferences,
          },
      ],
      'pantryProducts': [
        for (final product in pantry)
          {
            'id': product.id,
            'familyId': product.familyId,
            'name': product.name,
            'amount': product.amount,
            'unit': product.unit,
            'weightGrams': product.weightGrams,
            'expirationDate': product.expirationDate?.toIso8601String(),
          },
      ],
      'preferences': preferenceValues,
    });
  }

  BackupPreview inspect(String source) => _parse(source).preview;

  Future<BackupPreview> restore(String source) async {
    final backup = _parse(source);

    await _database.transaction(() async {
      await _database.delete(_database.pantryProducts).go();
      await _database.delete(_database.familyMembers).go();
      await _database.delete(_database.families).go();

      for (final family in backup.families) {
        await _database
            .into(_database.families)
            .insert(
              FamiliesCompanion.insert(
                id: Value(family.id),
                name: family.name,
                createdAt: family.createdAt,
              ),
            );
      }

      for (final member in backup.members) {
        await _database
            .into(_database.familyMembers)
            .insert(
              FamilyMembersCompanion.insert(
                id: Value(member.id),
                familyId: member.familyId,
                name: member.name,
                birthDate: Value(member.birthDate),
                gender: Value(member.gender),
                heightCm: Value(member.heightCm),
                weightKg: Value(member.weightKg),
                goal: Value(member.goal),
                activity: Value(member.activity),
                dietType: Value(member.dietType),
                allergies: Value(member.allergies),
                intolerances: Value(member.intolerances),
                dislikedFoods: Value(member.dislikedFoods),
                likedFoods: Value(member.likedFoods),
                preferences: Value(member.preferences),
              ),
            );
      }

      for (final product in backup.pantryProducts) {
        await _database
            .into(_database.pantryProducts)
            .insert(
              PantryProductsCompanion.insert(
                id: Value(product.id),
                familyId: product.familyId,
                name: product.name,
                amount: product.amount,
                unit: product.unit,
                weightGrams: Value(product.weightGrams),
                expirationDate: Value(product.expirationDate),
              ),
            );
      }
    });

    final preferences = await SharedPreferences.getInstance();
    for (final key in preferences.getKeys().toList()) {
      if (_isUserDataPreference(key)) {
        await preferences.remove(key);
      }
    }
    for (final entry in backup.preferences.entries) {
      await _writePreference(preferences, entry.key, entry.value);
    }

    return backup.preview;
  }

  Future<void> removeMemberLocalData({
    required int familyId,
    required int memberId,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('member_weight_progress_v1_$memberId');

    final scheduleKey = 'weekly_meal_schedule_v1_$familyId';
    final schedule = _decodeMap(preferences.getString(scheduleKey));
    if (schedule != null && schedule.remove('$memberId') != null) {
      await preferences.setString(scheduleKey, jsonEncode(schedule));
    }

    final planPrefix = 'weekly_meal_plan_v1_${familyId}_';
    for (final key in preferences.getKeys().where(
      (key) => key.startsWith(planPrefix),
    )) {
      final plan = _decodeMap(preferences.getString(key));
      final entries = plan?['entries'];
      if (entries is! List) continue;
      var changed = false;
      for (final rawEntry in entries) {
        if (rawEntry is! Map) continue;
        for (final field in const [
          'portions',
          'memberReplacements',
          'memberAdditions',
        ]) {
          final values = rawEntry[field];
          if (values is Map && values.remove('$memberId') != null) {
            changed = true;
          }
        }
      }
      if (changed) await preferences.setString(key, jsonEncode(plan));
    }

    final eventsKey = 'profile_change_events_v1_$familyId';
    final rawEvents = preferences.getString(eventsKey);
    if (rawEvents != null) {
      try {
        final decoded = jsonDecode(rawEvents);
        if (decoded is List) {
          final filtered = decoded.where((event) {
            return event is! Map || event['memberId'] != memberId;
          }).toList();
          if (filtered.length != decoded.length) {
            await preferences.setString(eventsKey, jsonEncode(filtered));
          }
        }
      } catch (_) {
        // Damaged optional tracking data must not prevent member deletion.
      }
    }
  }

  static bool _isUserDataPreference(String key) =>
      key == lastFamilyPreferenceKey ||
      key.startsWith('weekly_meal_plan_v1_') ||
      key.startsWith('weekly_meal_schedule_v1_') ||
      key.startsWith('member_weight_progress_v1_') ||
      key.startsWith('profile_change_events_v1_') ||
      key.startsWith('profile_change_revision_v1_') ||
      key.startsWith('profile_change_week_v1_');

  static Future<void> _writePreference(
    SharedPreferences preferences,
    String key,
    Object? value,
  ) async {
    final saved = switch (value) {
      String item => preferences.setString(key, item),
      bool item => preferences.setBool(key, item),
      int item => preferences.setInt(key, item),
      double item => preferences.setDouble(key, item),
      List<Object?> item when item.every((value) => value is String) =>
        preferences.setStringList(key, item.cast<String>()),
      _ => throw const FormatException(
        'Резервная копия содержит неподдерживаемое значение.',
      ),
    };
    if (!await saved) {
      throw StateError('Не удалось восстановить локальные настройки.');
    }
  }

  _ParsedBackup _parse(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map) {
        throw const FormatException('Некорректный формат файла.');
      }
      final json = Map<String, dynamic>.from(decoded);
      if (json['format'] != format || json['version'] != version) {
        throw const FormatException(
          'Это не поддерживаемая резервная копия Family Meal AI.',
        );
      }

      final createdAt = DateTime.parse(_requiredString(json, 'createdAt'));
      final families = _requiredList(
        json,
        'families',
      ).map((item) => _BackupFamily.fromJson(_map(item))).toList();
      final members = _requiredList(
        json,
        'familyMembers',
      ).map((item) => _BackupMember.fromJson(_map(item))).toList();
      final pantry = _requiredList(
        json,
        'pantryProducts',
      ).map((item) => _BackupPantryProduct.fromJson(_map(item))).toList();
      final rawPreferences = json['preferences'];
      if (rawPreferences is! Map) {
        throw const FormatException('Не найдены локальные данные меню.');
      }
      final preferences = <String, Object?>{};
      for (final entry in rawPreferences.entries) {
        final key = '${entry.key}';
        if (!_isUserDataPreference(key)) {
          throw const FormatException(
            'Резервная копия содержит неизвестные локальные данные.',
          );
        }
        _validatePreference(entry.value);
        preferences[key] = entry.value;
      }

      if (families.isEmpty) {
        throw const FormatException('В резервной копии нет семьи.');
      }
      _requireUnique(families.map((item) => item.id), 'семей');
      _requireUnique(members.map((item) => item.id), 'участников');
      _requireUnique(pantry.map((item) => item.id), 'запасов');
      final familyIds = families.map((item) => item.id).toSet();
      if (members.any((item) => !familyIds.contains(item.familyId)) ||
          pantry.any((item) => !familyIds.contains(item.familyId))) {
        throw const FormatException(
          'В резервной копии нарушены связи между данными.',
        );
      }

      return _ParsedBackup(
        preview: BackupPreview(
          createdAt: createdAt,
          familyCount: families.length,
          memberCount: members.length,
          pantryProductCount: pantry.length,
          familyNames: families.map((item) => item.name).toList(),
        ),
        families: families,
        members: members,
        pantryProducts: pantry,
        preferences: preferences,
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'Файл повреждён или не является резервной копией Family Meal AI.',
      );
    }
  }

  static Map<String, dynamic> _map(Object? value) {
    if (value is! Map) throw const FormatException('Повреждённая запись.');
    return Map<String, dynamic>.from(value);
  }

  static List<Object?> _requiredList(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! List) throw FormatException('Не найден раздел $key.');
    return value;
  }

  static String _requiredString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Не найдено поле $key.');
    }
    return value;
  }

  static int _requiredId(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! int || value <= 0) {
      throw FormatException('Некорректное поле $key.');
    }
    return value;
  }

  static double? _nullableDouble(Object? value) {
    if (value == null) return null;
    if (value is! num || !value.isFinite) {
      throw const FormatException('Некорректное числовое значение.');
    }
    return value.toDouble();
  }

  static String? _nullableString(Object? value) {
    if (value == null) return null;
    if (value is! String) {
      throw const FormatException('Некорректное текстовое значение.');
    }
    return value;
  }

  static DateTime? _nullableDate(Object? value) {
    final source = _nullableString(value);
    return source == null ? null : DateTime.parse(source);
  }

  static void _validatePreference(Object? value) {
    final valid =
        value is String ||
        value is bool ||
        value is int ||
        value is double ||
        (value is List && value.every((item) => item is String));
    if (!valid) {
      throw const FormatException('Некорректные локальные данные.');
    }
  }

  static void _requireUnique(Iterable<int> ids, String label) {
    final values = ids.toList();
    if (values.toSet().length != values.length) {
      throw FormatException('Повторяющиеся идентификаторы $label.');
    }
  }

  static Map<String, dynamic>? _decodeMap(String? source) {
    if (source == null) return null;
    try {
      final decoded = jsonDecode(source);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }
}

class _ParsedBackup {
  const _ParsedBackup({
    required this.preview,
    required this.families,
    required this.members,
    required this.pantryProducts,
    required this.preferences,
  });

  final BackupPreview preview;
  final List<_BackupFamily> families;
  final List<_BackupMember> members;
  final List<_BackupPantryProduct> pantryProducts;
  final Map<String, Object?> preferences;
}

class _BackupFamily {
  const _BackupFamily({
    required this.id,
    required this.name,
    required this.createdAt,
  });

  factory _BackupFamily.fromJson(Map<String, dynamic> json) {
    final name = AppBackupService._requiredString(json, 'name').trim();
    return _BackupFamily(
      id: AppBackupService._requiredId(json, 'id'),
      name: name,
      createdAt: DateTime.parse(
        AppBackupService._requiredString(json, 'createdAt'),
      ),
    );
  }

  final int id;
  final String name;
  final DateTime createdAt;
}

class _BackupMember {
  const _BackupMember({
    required this.id,
    required this.familyId,
    required this.name,
    this.birthDate,
    this.gender,
    this.heightCm,
    this.weightKg,
    this.goal,
    this.activity,
    this.dietType,
    this.allergies,
    this.intolerances,
    this.dislikedFoods,
    this.likedFoods,
    this.preferences,
  });

  factory _BackupMember.fromJson(Map<String, dynamic> json) => _BackupMember(
    id: AppBackupService._requiredId(json, 'id'),
    familyId: AppBackupService._requiredId(json, 'familyId'),
    name: AppBackupService._requiredString(json, 'name').trim(),
    birthDate: AppBackupService._nullableDate(json['birthDate']),
    gender: AppBackupService._nullableString(json['gender']),
    heightCm: AppBackupService._nullableDouble(json['heightCm']),
    weightKg: AppBackupService._nullableDouble(json['weightKg']),
    goal: AppBackupService._nullableString(json['goal']),
    activity: AppBackupService._nullableString(json['activity']),
    dietType: AppBackupService._nullableString(json['dietType']),
    allergies: AppBackupService._nullableString(json['allergies']),
    intolerances: AppBackupService._nullableString(json['intolerances']),
    dislikedFoods: AppBackupService._nullableString(json['dislikedFoods']),
    likedFoods: AppBackupService._nullableString(json['likedFoods']),
    preferences: AppBackupService._nullableString(json['preferences']),
  );

  final int id;
  final int familyId;
  final String name;
  final DateTime? birthDate;
  final String? gender;
  final double? heightCm;
  final double? weightKg;
  final String? goal;
  final String? activity;
  final String? dietType;
  final String? allergies;
  final String? intolerances;
  final String? dislikedFoods;
  final String? likedFoods;
  final String? preferences;
}

class _BackupPantryProduct {
  const _BackupPantryProduct({
    required this.id,
    required this.familyId,
    required this.name,
    required this.amount,
    required this.unit,
    this.weightGrams,
    this.expirationDate,
  });

  factory _BackupPantryProduct.fromJson(Map<String, dynamic> json) =>
      _BackupPantryProduct(
        id: AppBackupService._requiredId(json, 'id'),
        familyId: AppBackupService._requiredId(json, 'familyId'),
        name: AppBackupService._requiredString(json, 'name').trim(),
        amount: AppBackupService._requiredString(json, 'amount'),
        unit: AppBackupService._requiredString(json, 'unit'),
        weightGrams: AppBackupService._nullableDouble(json['weightGrams']),
        expirationDate: AppBackupService._nullableDate(json['expirationDate']),
      );

  final int id;
  final int familyId;
  final String name;
  final String amount;
  final String unit;
  final double? weightGrams;
  final DateTime? expirationDate;
}
