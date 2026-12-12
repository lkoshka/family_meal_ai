import 'package:family_meal_ai/services/weekly_meal_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('personal additions survive weekly plan save and load', () {
    final monday = DateTime(2026, 9, 21);
    final plan = WeeklyMealPlan(
      monday: monday,
      entries: [
        WeeklyMealEntry(
          day: 0,
          meal: MealTime.breakfast,
          recipeId: 10,
          portions: const {7: 1},
          memberAdditions: const {
            7: [PersonalMealAddition(name: 'Авокадо', grams: 80)],
          },
        ),
      ],
    );

    final restored = WeeklyMealPlan.decode(plan.encode(), monday);

    expect(restored.entries.single.memberAdditions[7]!.single.name, 'Авокадо');
    expect(restored.entries.single.memberAdditions[7]!.single.grams, 80);
  });

  test('personal additions are included in nutrition', () {
    final entry = WeeklyMealEntry(
      day: 0,
      meal: MealTime.breakfast,
      recipeId: 10,
      portions: const {7: 1},
      memberAdditions: const {
        7: [PersonalMealAddition(name: 'Авокадо', grams: 100)],
      },
    );
    const egg = PlannedIngredient(
      name: 'Яйцо',
      amount: 100,
      unit: 'г',
      recipeServings: 1,
      weightGrams: 100,
      caloriesPer100g: 150,
      proteinPer100g: 12,
      fatPer100g: 10,
      carbsPer100g: 1,
    );
    const avocado = PlannedIngredient(
      name: 'Авокадо',
      amount: 100,
      unit: 'г',
      recipeServings: 1,
      weightGrams: 100,
      caloriesPer100g: 160,
      proteinPer100g: 2,
      fatPer100g: 15,
      carbsPer100g: 9,
    );

    final value = WeeklyShoppingCalculator.nutrition(
      entry: entry,
      ingredients: const [egg],
      replacements: const {'авокадо': avocado},
      memberId: 7,
    );

    expect(value, isNotNull);
    expect(value!.calories, 310);
    expect(value.protein, 14);
    expect(value.fat, 25);
    expect(value.carbs, 10);
  });

  test('personal additions are included in the shopping list', () {
    final entry = WeeklyMealEntry(
      day: 0,
      meal: MealTime.breakfast,
      recipeId: 10,
      portions: const {7: 1},
      memberAdditions: const {
        7: [PersonalMealAddition(name: 'Авокадо', grams: 80)],
      },
    );

    final rows = WeeklyShoppingCalculator.calculate(
      entries: [entry],
      ingredients: const {10: <PlannedIngredient>[]},
      pantry: const [],
      replacementIngredients: const {},
    );

    expect(rows.single.name, 'Авокадо');
    expect(rows.single.required, 80);
    expect(rows.single.toBuy, 80);
  });
}
