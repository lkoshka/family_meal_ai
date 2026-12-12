import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:family_meal_ai/database/app_database.dart';
import 'package:family_meal_ai/services/pantry_nutrition.dart';

void main() {
  test('grams and kilograms give the same estimated nutrition', () {
    final grams = pantryNutritionLabel(
      amount: '250',
      unit: 'г',
      caloriesPer100g: 52,
      proteinPer100g: 0.3,
      fatPer100g: 0.2,
      carbsPer100g: 14,
    );
    final kilograms = pantryNutritionLabel(
      amount: '0,25',
      unit: 'кг',
      caloriesPer100g: 52,
      proteinPer100g: 0.3,
      fatPer100g: 0.2,
      carbsPer100g: 14,
    );
    expect(grams, kilograms);
    expect(grams, contains('130 ккал'));
    expect(grams, contains('У 35.0 г'));
  });

  test('pieces have no invented mass or total nutrition', () {
    expect(pantryWeightGrams('3', 'шт.'), isNull);
    expect(
      pantryNutritionLabel(
        amount: '3',
        unit: 'шт.',
        caloriesPer100g: 52,
        proteinPer100g: 0.3,
        fatPer100g: 0.2,
        carbsPer100g: 14,
      ),
      startsWith('На 100 г: 52 ккал'),
    );
    expect(pantryWeightGrams('не число', 'г'), isNull);
    expect(pantryWeightGrams('-2', 'кг'), isNull);
  });

  test('stores measured weight with a pantry item', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    try {
      await database.addFoodProduct(
        name: 'Яблоко (USDA 123)',
        state: 'raw',
        category: 'Фрукты',
        source: 'test',
        caloriesPer100g: 52,
        proteinPer100g: 0.3,
        fatPer100g: 0.2,
        carbsPer100g: 14,
      );
      await database.addProduct(
        familyId: 1,
        name: 'Яблоко',
        amount: '0,25',
        unit: 'кг',
        weightGrams: pantryWeightGrams('0,25', 'кг'),
      );
      final saved = (await database.getAllProducts(1)).single;
      expect(saved.weightGrams, 250);
      expect(saved.amount, '0,25');
      expect(await database.getFoodProductByExactName('Яблоко'), isNull);
      expect(
        (await database.getFoodProductByExactName('Яблоко (USDA 123)'))?.caloriesPer100g,
        52,
      );
    } finally {
      await database.close();
    }
  });
}
