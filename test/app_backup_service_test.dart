import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:family_meal_ai/database/app_database.dart';
import 'package:family_meal_ai/services/app_backup_service.dart';

void main() {
  late AppDatabase database;
  late AppBackupService backup;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    database = AppDatabase.forTesting(NativeDatabase.memory());
    backup = AppBackupService(database: database);
  });

  tearDown(() async {
    await database.close();
  });

  test('exports and restores all user-owned data', () async {
    final familyId = await database.createFamily('Kaminker');
    final memberId = await database.addFamilyMember(
      familyId: familyId,
      name: 'Elena',
    );
    await database.updateFamilyMember(
      id: memberId,
      name: 'Elena',
      heightCm: 157,
      weightKg: 68,
      goal: 'weight_loss',
      activity: 'moderate',
      dietType: 'keto',
    );
    await database.addProduct(
      familyId: familyId,
      name: 'Яйца',
      amount: '10',
      unit: 'шт.',
      weightGrams: 600,
    );

    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(
      AppBackupService.lastFamilyPreferenceKey,
      familyId,
    );
    await preferences.setString(
      'weekly_meal_plan_v1_${familyId}_2026-11-16',
      jsonEncode({'monday': '2026-11-16T00:00:00.000', 'entries': []}),
    );
    await preferences.setString(
      'member_weight_progress_v1_$memberId',
      jsonEncode({
        'targetWeightKg': 60,
        'measurements': [
          {'date': '2026-11-21T00:00:00.000', 'weightKg': 68},
        ],
      }),
    );

    final source = await backup.createBackup();
    final preview = backup.inspect(source);
    expect(preview.familyNames, ['Kaminker']);
    expect(preview.memberCount, 1);
    expect(preview.pantryProductCount, 1);

    await database.delete(database.pantryProducts).go();
    await database.delete(database.familyMembers).go();
    await database.delete(database.families).go();
    await preferences.clear();

    await backup.restore(source);

    final families = await database.getAllFamilies();
    final members = await database.getFamilyMembers(familyId);
    final pantry = await database.getAllProducts(familyId);
    expect(families.single.name, 'Kaminker');
    expect(members.single.name, 'Elena');
    expect(members.single.dietType, 'keto');
    expect(pantry.single.name, 'Яйца');
    expect(
      preferences.getInt(AppBackupService.lastFamilyPreferenceKey),
      familyId,
    );
    expect(
      preferences.getString('member_weight_progress_v1_$memberId'),
      isNotNull,
    );
  });

  test('rejects a damaged backup before changing the database', () async {
    await database.createFamily('Safe family');

    await expectLater(
      backup.restore('{"format":"wrong","version":1}'),
      throwsA(isA<FormatException>()),
    );

    expect((await database.getAllFamilies()).single.name, 'Safe family');
  });

  test('removes deleted member data from local plans and history', () async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'member_weight_progress_v1_8',
      '{"measurements":[]}',
    );
    await preferences.setString(
      'weekly_meal_schedule_v1_3',
      jsonEncode({
        '8': ['breakfast'],
        '9': ['dinner'],
      }),
    );
    await preferences.setString(
      'weekly_meal_plan_v1_3_2026-11-16',
      jsonEncode({
        'monday': '2026-11-16T00:00:00.000',
        'entries': [
          {
            'day': 0,
            'meal': 'dinner',
            'recipeId': 1,
            'portions': {'8': 1.0, '9': 1.2},
            'memberReplacements': {
              '8': {'Рис': 'Брокколи'},
            },
            'memberAdditions': {
              '8': [
                {'name': 'Авокадо', 'grams': 50},
              ],
            },
          },
        ],
      }),
    );

    await backup.removeMemberLocalData(familyId: 3, memberId: 8);

    expect(preferences.getString('member_weight_progress_v1_8'), isNull);
    final schedule = jsonDecode(
      preferences.getString('weekly_meal_schedule_v1_3')!,
    ) as Map<String, dynamic>;
    expect(schedule, isNot(contains('8')));
    expect(schedule, contains('9'));
    final plan = jsonDecode(
      preferences.getString('weekly_meal_plan_v1_3_2026-11-16')!,
    ) as Map<String, dynamic>;
    final entry = (plan['entries'] as List).single as Map<String, dynamic>;
    expect(entry['portions'], isNot(contains('8')));
    expect(entry['portions'], contains('9'));
    expect(entry['memberReplacements'], isNot(contains('8')));
    expect(entry['memberAdditions'], isNot(contains('8')));
  });
}
