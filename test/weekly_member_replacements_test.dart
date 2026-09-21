import 'package:family_meal_ai/services/weekly_meal_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const potato = PlannedIngredient(
    name: 'Картофель',
    amount: 200,
    unit: 'г',
    recipeServings: 2,
    weightGrams: 200,
    caloriesPer100g: 80,
    proteinPer100g: 2,
    fatPer100g: 0.1,
    carbsPer100g: 17,
  );
  const broccoli = PlannedIngredient(
    name: 'Брокколи',
    amount: 200,
    unit: 'г',
    recipeServings: 2,
    weightGrams: 200,
    caloriesPer100g: 35,
    proteinPer100g: 3,
    fatPer100g: 0.4,
    carbsPer100g: 7,
  );
  final replacementCatalog = <String, PlannedIngredient>{'брокколи': broccoli};

  test('one person gets replacement, the other keeps original ingredient', () {
    final entry = WeeklyMealEntry(
      day: 0,
      meal: MealTime.dinner,
      recipeId: 4,
      portions: {11: 1.5, 12: 0.5},
      memberReplacements: {
        11: {'Картофель': 'Брокколи'},
      },
    );
    final shopping = WeeklyShoppingCalculator.calculate(
      entries: [entry],
      ingredients: {
        4: [potato],
      },
      pantry: const [PantryStock('Брокколи', 50)],
      replacementIngredients: replacementCatalog,
    );
    expect(shopping.length, 2);
    final byName = {for (final item in shopping) item.name: item};
    expect(byName['Брокколи']!.required, 150);
    expect(byName['Брокколи']!.toBuy, 100);
    expect(byName['Картофель']!.required, 50);
    expect(byName['Картофель']!.toBuy, 50);
    expect(
      WeeklyShoppingCalculator.nutrition(
        entry: entry,
        ingredients: [potato],
        replacements: replacementCatalog,
        memberId: 11,
      )!.calories,
      52.5,
    );
    expect(
      WeeklyShoppingCalculator.nutrition(
        entry: entry,
        ingredients: [potato],
        replacements: replacementCatalog,
        memberId: 12,
      )!.calories,
      40,
    );
    expect(
      WeeklyShoppingCalculator.nutrition(
        entry: entry,
        ingredients: [potato],
        replacements: replacementCatalog,
      )!.calories,
      92.5,
    );
  });

  test('existing whole-family replacement survives load and can be cleared'
      ' for just one person', () {
    final original = WeeklyMealEntry(
      day: 1,
      meal: MealTime.lunch,
      recipeId: 4,
      portions: {11: 1, 12: 1},
      replacements: {'Картофель': 'Брокколи'},
    );
    final monday = DateTime(2026, 9, 14);
    final old = WeeklyMealPlan(monday: monday, entries: [original]);
    final loaded = WeeklyMealPlan.decode(old.encode(), monday).entries.single;
    expect(loaded.replacementFor(11, 'Картофель'), 'Брокколи');
    expect(loaded.replacementFor(12, 'Картофель'), 'Брокколи');
    final edited = WeeklyMealEntry(
      day: loaded.day,
      meal: loaded.meal,
      recipeId: loaded.recipeId,
      portions: loaded.portions,
      replacements: loaded.replacements,
      memberReplacements: {
        12: {'Картофель': ''},
      },
    );
    final restored = WeeklyMealPlan.decode(
      WeeklyMealPlan(monday: monday, entries: [edited]).encode(),
      monday,
    ).entries.single;
    expect(restored.replacementFor(11, 'Картофель'), 'Брокколи');
    expect(restored.replacementFor(12, 'Картофель'), isNull);
    final shopping = WeeklyShoppingCalculator.calculate(
      entries: [restored],
      ingredients: {
        4: [potato],
      },
      pantry: const [],
      replacementIngredients: replacementCatalog,
    );
    expect(
      {for (final item in shopping) item.name: item.required},
      {'Брокколи': 100, 'Картофель': 100},
    );
  });

  test('zero portion does not add ingredients or nutrition', () {
    final entry = WeeklyMealEntry(
      day: 0,
      meal: MealTime.breakfast,
      recipeId: 4,
      portions: {11: 0, 12: 1},
      memberReplacements: {
        11: {'Картофель': 'Брокколи'},
      },
    );
    final shopping = WeeklyShoppingCalculator.calculate(
      entries: [entry],
      ingredients: {
        4: [potato],
      },
      pantry: const [],
      replacementIngredients: replacementCatalog,
    );
    expect(shopping.single.name, 'Картофель');
    expect(shopping.single.required, 100);
    expect(
      WeeklyShoppingCalculator.nutrition(
        entry: entry,
        ingredients: [potato],
        replacements: replacementCatalog,
        memberId: 11,
      )!.calories,
      0,
    );
  });

  test('omitted allergen stays for family but not for allergic member', () {
    final entry = WeeklyMealEntry(
      day: 0,
      meal: MealTime.dinner,
      recipeId: 4,
      portions: {11: 1, 12: 1},
      memberReplacements: {
        11: {'Картофель': WeeklyMealEntry.omitIngredient},
      },
    );
    final shopping = WeeklyShoppingCalculator.calculate(
      entries: [entry],
      ingredients: {
        4: [potato],
      },
      pantry: const [],
      replacementIngredients: replacementCatalog,
    );

    expect(shopping.single.name, 'Картофель');
    expect(shopping.single.required, 100);
    expect(
      WeeklyShoppingCalculator.nutrition(
        entry: entry,
        ingredients: [potato],
        replacements: replacementCatalog,
        memberId: 11,
      )!.calories,
      0,
    );
    expect(
      WeeklyShoppingCalculator.nutrition(
        entry: entry,
        ingredients: [potato],
        replacements: replacementCatalog,
        memberId: 12,
      )!.calories,
      80,
    );
  });
}
