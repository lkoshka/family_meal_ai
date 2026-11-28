import '../database/app_database.dart';

/// Weekly plans persist these IDs. Keep them stable and outside SQLite's
/// automatically assigned recipe IDs.
class LightSnackCatalog {
  static Iterable<({Recipe recipe, RecipeIngredient ingredient})> get entries sync* {
    const products = [
      (id: -1001, name: 'Греческий йогурт без сахара', grams: 170.0,
        kcal: 97.0, protein: 9.0, fat: 5.0, carbs: 4.0,
        diets: 'vegetarian,mediterranean,keto', allergens: 'молоко,лактоза'),
      (id: -1002, name: 'Миндаль', grams: 30.0,
        kcal: 579.0, protein: 21.2, fat: 49.9, carbs: 21.6,
        diets: 'vegan,mediterranean,keto', allergens: 'орехи'),
      (id: -1003, name: 'Яблоко', grams: 180.0,
        kcal: 52.0, protein: 0.3, fat: 0.2, carbs: 13.8,
        diets: 'vegan,mediterranean', allergens: ''),
      (id: -1004, name: 'Малина', grams: 125.0,
        kcal: 52.0, protein: 1.2, fat: 0.7, carbs: 11.9,
        diets: 'vegan,mediterranean,keto', allergens: ''),
    ];
    for (final product in products) {
      final scale = product.grams / 100;
      yield (
        recipe: Recipe(
          id: product.id,
          name: product.name,
          description: 'Перекус',
          instructions: '',
          prepMinutes: 1,
          servings: 1,
          caloriesPerServing: product.kcal * scale,
          proteinPerServing: product.protein * scale,
          fatPerServing: product.fat * scale,
          carbsPerServing: product.carbs * scale,
          dietTypes: product.diets,
          allergens: product.allergens,
          isBuiltIn: true,
        ),
        ingredient: RecipeIngredient(
          id: product.id,
          recipeId: product.id,
          name: product.name,
          amount: product.grams,
          unit: 'г',
          weightGrams: product.grams,
          caloriesPer100g: product.kcal,
          proteinPer100g: product.protein,
          fatPer100g: product.fat,
          carbsPer100g: product.carbs,
        ),
      );
    }
  }

  static bool contains(int id) => id <= -1001 && id >= -1004;
}
