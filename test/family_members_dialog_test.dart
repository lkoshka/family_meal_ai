import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:family_meal_ai/database/app_database.dart';
import 'package:family_meal_ai/screens/family_members_screen.dart';
import 'package:family_meal_ai/theme/app_theme.dart';

void main() {
  testWidgets('adds several family members through consecutive dialogs', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);

    final familyId = await database.createFamily('test');

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: FamilyMembersScreen(
          familyId: familyId,
          familyName: 'test',
          database: database,
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final name in const ['Elena', 'Gleb', 'Karina']) {
      final addMemberButton = find.text('Добавить члена семьи');
      await tester.ensureVisible(addMemberButton);
      await tester.tap(addMemberButton);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), name);
      await tester.tap(find.widgetWithText(FilledButton, 'Добавить'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    }

    final members = await database.getFamilyMembers(familyId);
    expect(members.map((member) => member.name), ['Elena', 'Gleb', 'Karina']);
  });
}
