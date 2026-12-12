import 'package:family_meal_ai/database/app_database.dart';
import 'package:family_meal_ai/services/family_meal_compatibility_service.dart';
import 'package:family_meal_ai/services/weekly_meal_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('seafood dislike matches shrimp and provides concrete alternatives', () {
    const member = FamilyMember(
      id: 1,
      familyId: 1,
      name: 'Member',
      dietType: 'omnivore',
      dislikedFoods: '["морепродукты"]',
    );
    const recipe = Recipe(
      id: 1,
      name: 'Креветки с кабачком',
      description: '',
      instructions: '',
      servings: 2,
      caloriesPerServing: 400,
      proteinPerServing: 30,
      fatPerServing: 20,
      carbsPerServing: 10,
      allergens: 'креветки,морепродукты',
      isBuiltIn: true,
    );
    const shrimp = RecipeIngredient(
      id: 1,
      recipeId: 1,
      name: 'Креветки',
      amount: 300,
      unit: 'г',
      weightGrams: 300,
    );

    final result = FamilyMealCompatibilityService.checkRecipe(
      recipe: recipe,
      members: const [member],
      ingredients: const [shrimp],
    );

    expect(result.level, MealCompatibilityLevel.needsAdaptation);
    expect(result.members.single.dislikedMatches, contains('морепродукты'));
    expect(result.members.single.dislikedIngredientMatches, {
      'Креветки': 'морепродукты',
    });
    expect(
      result.members.single.adaptationSuggestions.single,
      contains('белую рыбу, курицу, индейку или тофу'),
    );
    expect(IngredientSuggestions.alternatives['Креветки'], [
      'Филе белой рыбы',
      'Куриная грудка',
      'Филе индейки',
      'Тофу',
    ]);
    expect(IngredientSuggestions.alternatives['Баклажан'], [
      'Кабачок',
      'Шампиньоны',
      'Перец сладкий',
    ]);
  });

  test('ingredient allergy is a personal adaptation, not a family ban', () {
    const member = FamilyMember(
      id: 2,
      familyId: 1,
      name: 'Алла',
      dietType: 'omnivore',
      allergies: '["петрушка"]',
    );
    const recipe = Recipe(
      id: 2,
      name: 'Салат с петрушкой',
      description: '',
      instructions: '',
      servings: 2,
      caloriesPerServing: 100,
      proteinPerServing: 2,
      fatPerServing: 5,
      carbsPerServing: 10,
      allergens: 'петрушка',
      isBuiltIn: true,
    );
    const parsley = RecipeIngredient(
      id: 2,
      recipeId: 2,
      name: 'Петрушка',
      amount: 10,
      unit: 'г',
      weightGrams: 10,
    );

    final result = FamilyMealCompatibilityService.checkRecipe(
      recipe: recipe,
      members: const [member],
      ingredients: const [parsley],
    );

    expect(result.level, MealCompatibilityLevel.needsAdaptation);
    expect(result.members.single.hardRestrictions, isEmpty);
    expect(result.members.single.allergyIngredientMatches, {
      'Петрушка': 'петрушка',
    });
  });
}
