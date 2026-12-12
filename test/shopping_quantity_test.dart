import 'package:family_meal_ai/services/weekly_meal_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shopping list uses pieces, millilitres, and grams', () {
    final entry = WeeklyMealEntry(
      day: 0,
      meal: MealTime.lunch,
      recipeId: 10,
      portions: const {1: 1.25, 2: 2},
    );

    final rows = WeeklyShoppingCalculator.calculate(
      entries: [entry],
      ingredients: const {
        10: [
          PlannedIngredient(
            name: 'Яйцо',
            amount: 300,
            unit: 'г',
            weightGrams: 300,
            recipeServings: 2,
          ),
          PlannedIngredient(
            name: 'Молоко',
            amount: 206,
            unit: 'г',
            weightGrams: 206,
            recipeServings: 2,
          ),
          PlannedIngredient(
            name: 'Куриное филе',
            amount: 400,
            unit: 'г',
            weightGrams: 400,
            recipeServings: 2,
          ),
        ],
      },
      pantry: const [],
      replacementIngredients: const {},
    );

    final byName = {for (final row in rows) row.name: row};
    expect(byName['Яйцо']!.required, 10);
    expect(byName['Яйцо']!.unit, 'шт.');
    expect(byName['Молоко']!.required, closeTo(325, 0.001));
    expect(byName['Молоко']!.unit, 'мл');
    expect(byName['Куриное филе']!.required, 650);
    expect(byName['Куриное филе']!.unit, 'г');
  });

  test('zero portions are excluded and liquids aggregate across meals', () {
    final entries = [
      WeeklyMealEntry(
        day: 0,
        meal: MealTime.lunch,
        recipeId: 20,
        portions: const {1: 0, 2: 1},
      ),
      WeeklyMealEntry(
        day: 1,
        meal: MealTime.dinner,
        recipeId: 20,
        portions: const {1: 1, 2: 1},
      ),
    ];

    final rows = WeeklyShoppingCalculator.calculate(
      entries: entries,
      ingredients: const {
        20: [
          PlannedIngredient(
            name: 'Оливковое масло',
            amount: 18.4,
            unit: 'г',
            weightGrams: 18.4,
            recipeServings: 1,
          ),
        ],
      },
      pantry: const [],
      replacementIngredients: const {},
    );

    expect(rows.single.name, 'Оливковое масло');
    expect(rows.single.required, closeTo(60, 0.001));
    expect(rows.single.unit, 'мл');
    expect(rows.single.stockVerified, isFalse);
  });

  test('tuna in its own juice remains a solid measured in grams', () {
    final rows = WeeklyShoppingCalculator.calculate(
      entries: [
        WeeklyMealEntry(
          day: 0,
          meal: MealTime.snack,
          recipeId: 30,
          portions: const {1: 1},
        ),
      ],
      ingredients: const {
        30: [
          PlannedIngredient(
            name: 'Тунец в собственном соку',
            amount: 190,
            unit: 'г',
            weightGrams: 190,
            recipeServings: 2,
          ),
        ],
      },
      pantry: const [],
      replacementIngredients: const {},
    );

    expect(rows.single.required, 95);
    expect(rows.single.unit, 'г');
    expect(rows.single.stockVerified, isTrue);
  });
}
