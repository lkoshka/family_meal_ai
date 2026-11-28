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
      (id: -1005, name: 'Клубника', grams: 150.0,
        kcal: 32.0, protein: 0.7, fat: 0.3, carbs: 7.7,
        diets: 'vegan,mediterranean,keto', allergens: ''),
      (id: -1006, name: 'Голубика', grams: 100.0,
        kcal: 57.0, protein: 0.7, fat: 0.3, carbs: 14.5,
        diets: 'vegan,mediterranean', allergens: ''),
      (id: -1007, name: 'Груша', grams: 165.0,
        kcal: 57.0, protein: 0.4, fat: 0.1, carbs: 15.2,
        diets: 'vegan,mediterranean', allergens: ''),
      (id: -1008, name: 'Киви', grams: 150.0,
        kcal: 61.0, protein: 1.1, fat: 0.5, carbs: 14.7,
        diets: 'vegan,mediterranean', allergens: ''),
      (id: -1009, name: 'Грецкие орехи', grams: 28.0,
        kcal: 654.0, protein: 15.2, fat: 65.2, carbs: 13.7,
        diets: 'vegan,mediterranean,keto', allergens: 'орехи'),
      (id: -1010, name: 'Фисташки', grams: 28.0,
        kcal: 562.0, protein: 20.2, fat: 45.3, carbs: 27.2,
        diets: 'vegan,mediterranean,keto', allergens: 'орехи'),
      (id: -1011, name: 'Тыквенные семечки', grams: 28.0,
        kcal: 559.0, protein: 30.2, fat: 49.1, carbs: 10.7,
        diets: 'vegan,mediterranean,keto', allergens: ''),
      (id: -1012, name: 'Творог', grams: 120.0,
        kcal: 121.0, protein: 17.2, fat: 5.0, carbs: 1.8,
        diets: 'vegetarian,mediterranean,keto', allergens: 'молоко,лактоза'),
      (id: -1013, name: 'Яйцо вкрутую', grams: 100.0,
        kcal: 155.0, protein: 12.6, fat: 10.6, carbs: 1.1,
        diets: 'vegetarian,mediterranean,keto', allergens: 'яйца'),
      (id: -1014, name: 'Авокадо', grams: 100.0,
        kcal: 160.0, protein: 2.0, fat: 14.7, carbs: 8.5,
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

  static bool contains(int id) => id <= -1001 && id >= -1014;
}
