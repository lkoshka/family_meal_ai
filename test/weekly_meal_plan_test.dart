import 'package:flutter_test/flutter_test.dart';
import 'package:family_meal_ai/services/weekly_meal_plan.dart';

void main() {
  test('seven-day plan round-trips and isolates families and weeks', () {
    final monday = WeeklyMealPlan.weekStart(DateTime(2026, 9, 17));
    expect(monday, DateTime(2026, 9, 14));
    final plan = WeeklyMealPlan(monday: monday, entries: [
      WeeklyMealEntry(day: 0, meal: MealTime.dinner, recipeId: 12,
          portions: {3: 1.5, 4: 0.5},
          replacements: {'Картофель': 'Брокколи'}),
    ]);
    final restored = WeeklyMealPlan.decode(plan.encode(), monday);
    expect(restored.entries.single.totalPortions, 2);
    expect(restored.entries.single.replacements['Картофель'], 'Брокколи');
    expect(WeeklyMealPlan.storageKey(1, monday),
        isNot(WeeklyMealPlan.storageKey(2, monday)));
    expect(WeeklyMealPlan.storageKey(1, monday),
        isNot(WeeklyMealPlan.storageKey(1, monday.add(const Duration(days: 7)))));
    expect(() => WeeklyMealPlan.decode(plan.encode(), monday.add(const Duration(days: 7))),
        throwsFormatException);
  });

  test('purchases sum every meal and subtract measured pantry once', () {
    final meals = [
      WeeklyMealEntry(day: 0, meal: MealTime.lunch, recipeId: 1,
          portions: {1: 1, 2: 0.5}),
      WeeklyMealEntry(day: 1, meal: MealTime.dinner, recipeId: 1,
          portions: {1: 1, 2: 0.5}),
    ];
    final result = WeeklyShoppingCalculator.calculate(
      entries: meals,
      ingredients: {1: const [
        PlannedIngredient(name: 'Брокколи', amount: 200, unit: 'г',
            recipeServings: 2, weightGrams: 200),
      ]},
      pantry: const [PantryStock(' брокколи ', 100)],
      replacementIngredients: const {},
    );
    expect(result.single.required, 300);
    expect(result.single.available, 100);
    expect(result.single.toBuy, 200);
  });

  test('unmeasured pantry never silently reduces the grocery quantity', () {
    final rows = WeeklyShoppingCalculator.calculate(
      entries: [WeeklyMealEntry(day: 0, meal: MealTime.breakfast,
          recipeId: 1, portions: {1: 1})],
      ingredients: {1: const [
        PlannedIngredient(name: 'Яйцо', amount: 2, unit: 'шт.', recipeServings: 1),
      ]},
      pantry: const [PantryStock('Яйцо', null)],
      replacementIngredients: const {},
    );
    expect(rows.single.toBuy, 2);
    expect(rows.single.unit, 'шт.');
    expect(rows.single.stockVerified, isFalse);
  });

  test('confirmed replacement changes groceries and calculated nutrition', () {
    final original = const PlannedIngredient(name: 'Картофель', amount: 200,
        unit: 'г', weightGrams: 200, recipeServings: 2,
        caloriesPer100g: 80, proteinPer100g: 2,
        fatPer100g: 0.1, carbsPer100g: 17);
    final alternative = const PlannedIngredient(name: 'Брокколи', amount: 100,
        unit: 'г', weightGrams: 100, recipeServings: 1,
        caloriesPer100g: 35, proteinPer100g: 3,
        fatPer100g: 0.4, carbsPer100g: 7);
    final entry = WeeklyMealEntry(day: 0, meal: MealTime.dinner,
        recipeId: 1, portions: {1: 1, 2: 1},
        replacements: {'Картофель': 'Брокколи'});
    final items = WeeklyShoppingCalculator.calculate(
      entries: [entry], ingredients: {1: [original]}, pantry: const [],
      replacementIngredients: {'брокколи': alternative},
    );
    expect(items.single.name, 'Брокколи');
    expect(items.single.toBuy, 200);
    final nutrition = WeeklyShoppingCalculator.nutrition(
      entry: entry, ingredients: [original],
      replacements: {'брокколи': alternative},
    );
    expect(nutrition!.calories, 70);
    expect(nutrition.carbs, 14);
  });
}
