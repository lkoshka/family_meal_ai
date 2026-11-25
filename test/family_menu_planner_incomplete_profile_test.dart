import 'package:flutter_test/flutter_test.dart';

import 'package:family_meal_ai/database/app_database.dart';
import 'package:family_meal_ai/services/family_menu_planner.dart';

void main() {
  test('keeps complete profiles usable when a new profile is incomplete', () {
    final complete = FamilyMember(
      id: 1,
      familyId: 1,
      name: 'Elena',
      birthDate: DateTime(1979, 1, 1),
      gender: 'female',
      heightCm: 157,
      weightKg: 68,
      goal: 'weight_loss',
      activity: 'moderate',
    );
    const incomplete = FamilyMember(id: 2, familyId: 1, name: 'New member');

    final plan = FamilyMenuPlanner.createMealPlan(
      members: [complete, incomplete],
    );

    expect(plan.portions, hasLength(1));
    expect(plan.portions.single.memberId, complete.id);
  });

  test('returns an empty plan when every profile is incomplete', () {
    const incomplete = FamilyMember(id: 1, familyId: 1, name: 'New member');

    final plan = FamilyMenuPlanner.createMealPlan(members: [incomplete]);

    expect(plan.portions, isEmpty);
  });
}
