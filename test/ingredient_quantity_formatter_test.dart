import 'package:family_meal_ai/services/ingredient_quantity_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shows eggs as whole items for cooking', () {
    final value = IngredientQuantityFormatter.format(
      name: 'Яйцо',
      amount: 300,
      unit: 'г',
      weightGrams: 300,
      multiplier: 0.75,
      forCooking: true,
    );

    expect(value.text, '5 шт.');
  });

  test('shows a personal egg amount as a whole item count', () {
    final lower = IngredientQuantityFormatter.format(
      name: 'Яйцо',
      amount: 120,
      unit: 'г',
      weightGrams: 120,
      multiplier: 1,
    );
    final upper = IngredientQuantityFormatter.format(
      name: 'Яйцо',
      amount: 130,
      unit: 'г',
      weightGrams: 130,
      multiplier: 1,
    );

    expect(lower.text, '2 шт.');
    expect(upper.text, '3 шт.');
  });

  test('shows milk in millilitres', () {
    final value = IngredientQuantityFormatter.format(
      name: 'Молоко',
      amount: 206,
      unit: 'г',
      weightGrams: 206,
      multiplier: 1,
    );

    expect(value.text, '200 мл');
  });

  test('shows olive oil in millilitres using its density', () {
    final value = IngredientQuantityFormatter.format(
      name: 'Оливковое масло',
      amount: 18.4,
      unit: 'г',
      weightGrams: 18.4,
      multiplier: 1,
    );

    expect(value.text, '20 мл');
  });

  test('keeps solid ingredients in grams', () {
    final value = IngredientQuantityFormatter.format(
      name: 'Куриное филе',
      amount: 600,
      unit: 'г',
      weightGrams: 600,
      multiplier: 0.5,
    );

    expect(value.text, '300 г');
  });
}
