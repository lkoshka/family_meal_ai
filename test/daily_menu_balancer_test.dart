import 'package:family_meal_ai/services/daily_menu_balancer.dart';
import 'package:family_meal_ai/services/weekly_meal_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('balances a complete day to the calorie target', () {
    final result = DailyMenuBalancer.balance(
      targetCalories: 1800,
      meals: const [
        DailyMealBalanceInput(
          meal: MealTime.breakfast,
          caloriesPerPortion: 500,
        ),
        DailyMealBalanceInput(meal: MealTime.lunch, caloriesPerPortion: 400),
        DailyMealBalanceInput(meal: MealTime.dinner, caloriesPerPortion: 600),
        DailyMealBalanceInput(meal: MealTime.snack, caloriesPerPortion: 300),
      ],
    );

    expect(result.portions[MealTime.breakfast], 1);
    expect(result.portions[MealTime.lunch], 1);
    expect(result.portions[MealTime.dinner], 1);
    expect(result.portions[MealTime.snack], 1);
    expect(result.totalCalories, 1800);
    expect(result.difference, 0);
  });

  test('normalizes meal shares when breakfast is disabled', () {
    final result = DailyMenuBalancer.balance(
      targetCalories: 1200,
      meals: const [
        DailyMealBalanceInput(meal: MealTime.lunch, caloriesPerPortion: 450),
        DailyMealBalanceInput(meal: MealTime.dinner, caloriesPerPortion: 450),
        DailyMealBalanceInput(meal: MealTime.snack, caloriesPerPortion: 300),
      ],
    );

    expect(result.portions, isNot(contains(MealTime.breakfast)));
    expect(result.totalCalories, 1200);
  });

  test('uses a smaller portion for a higher-calorie recipe', () {
    final result = DailyMenuBalancer.balance(
      targetCalories: 1400,
      meals: const [
        DailyMealBalanceInput(
          meal: MealTime.breakfast,
          caloriesPerPortion: 500,
        ),
        DailyMealBalanceInput(meal: MealTime.lunch, caloriesPerPortion: 400),
        DailyMealBalanceInput(meal: MealTime.dinner, caloriesPerPortion: 1200),
        DailyMealBalanceInput(meal: MealTime.snack, caloriesPerPortion: 300),
      ],
    );

    expect(result.portions[MealTime.dinner], 0.5);
    expect(result.totalCalories, 1400);
  });

  test('never creates a portion smaller than one half', () {
    final result = DailyMenuBalancer.balance(
      targetCalories: 300,
      meals: const [
        DailyMealBalanceInput(meal: MealTime.dinner, caloriesPerPortion: 1000),
      ],
    );

    expect(result.portions[MealTime.dinner], 0.5);
    expect(result.totalCalories, 500);
  });

  test('checks all portion combinations instead of stopping locally', () {
    final result = DailyMenuBalancer.balance(
      targetCalories: 1000,
      meals: const [
        DailyMealBalanceInput(
          meal: MealTime.breakfast,
          caloriesPerPortion: 293,
        ),
        DailyMealBalanceInput(meal: MealTime.lunch, caloriesPerPortion: 282),
        DailyMealBalanceInput(meal: MealTime.dinner, caloriesPerPortion: 300),
        DailyMealBalanceInput(meal: MealTime.snack, caloriesPerPortion: 219),
      ],
    );

    expect(result.difference.abs(), lessThan(75));
  });

  test('chooses a recipe replacement when portions cannot close a deficit', () {
    final decision = DailyMenuBalancer.chooseReplacement(
      profiles: const [
        DailyMemberBalanceProfile(
          memberId: 7,
          targetCalories: 1000,
          caloriesPerPortion: {
            MealTime.breakfast: 50,
            MealTime.lunch: 50,
            MealTime.dinner: 50,
            MealTime.snack: 50,
          },
        ),
      ],
      options: const [
        DailyMealReplacementOption(
          meal: MealTime.dinner,
          recipeId: 10,
          caloriesPerPortionByMember: {7: 100},
        ),
        DailyMealReplacementOption(
          meal: MealTime.dinner,
          recipeId: 20,
          caloriesPerPortionByMember: {7: 900},
        ),
      ],
    );

    expect(decision, isNotNull);
    expect(decision!.option.recipeId, 20);
    expect(decision.balances[7]!.difference.abs(), lessThan(100));
  });

  test('keeps main meals within one and a quarter standard plates', () {
    final result = DailyMenuBalancer.balance(
      targetCalories: 3000,
      meals: const [
        DailyMealBalanceInput(
          meal: MealTime.breakfast,
          caloriesPerPortion: 100,
        ),
        DailyMealBalanceInput(meal: MealTime.lunch, caloriesPerPortion: 100),
        DailyMealBalanceInput(meal: MealTime.dinner, caloriesPerPortion: 100),
        DailyMealBalanceInput(meal: MealTime.snack, caloriesPerPortion: 100),
      ],
    );

    expect(result.portions[MealTime.breakfast], 1);
    expect(result.portions[MealTime.lunch], 1.25);
    expect(result.portions[MealTime.dinner], 1.25);
    expect(result.portions[MealTime.snack], 1);
  });

  test('allows larger individual main meals when only two meals are eaten', () {
    final result = DailyMenuBalancer.balance(
      targetCalories: 1600,
      meals: const [
        DailyMealBalanceInput(meal: MealTime.lunch, caloriesPerPortion: 400),
        DailyMealBalanceInput(meal: MealTime.dinner, caloriesPerPortion: 400),
      ],
      maximumPortionsByMeal: const {MealTime.lunch: 2, MealTime.dinner: 2},
    );

    expect(result.portions[MealTime.lunch], 2);
    expect(result.portions[MealTime.dinner], 2);
    expect(result.totalCalories, 1600);
  });

  test('schedule cap limits whole-recipe growth for two-meal members', () {
    expect(
      DailyMenuBalancer.maximumPortionsForSchedule(
        MealTime.lunch,
        enabledMeals: 2,
      ),
      2.0,
    );
    expect(
      DailyMenuBalancer.maximumPortionsForSchedule(
        MealTime.dinner,
        enabledMeals: 4,
      ),
      1.25,
    );
    expect(
      DailyMenuBalancer.maximumPortionsForSchedule(
        MealTime.breakfast,
        enabledMeals: 2,
      ),
      1,
    );
  });

  test(
    'does not replace a recipe when portions are already close to target',
    () {
      final decision = DailyMenuBalancer.chooseReplacement(
        profiles: const [
          DailyMemberBalanceProfile(
            memberId: 7,
            targetCalories: 1000,
            caloriesPerPortion: {
              MealTime.breakfast: 250,
              MealTime.lunch: 250,
              MealTime.dinner: 250,
              MealTime.snack: 250,
            },
          ),
        ],
        options: const [
          DailyMealReplacementOption(
            meal: MealTime.dinner,
            recipeId: 20,
            caloriesPerPortionByMember: {7: 500},
          ),
        ],
      );

      expect(decision, isNull);
    },
  );

  test('two-meal schedule can close a realistic calorie deficit', () {
    final maximum = DailyMenuBalancer.maximumPortionsForSchedule(
      MealTime.lunch,
      enabledMeals: 2,
    );
    final result = DailyMenuBalancer.balance(
      targetCalories: 1708,
      meals: const [
        DailyMealBalanceInput(meal: MealTime.lunch, caloriesPerPortion: 408),
        DailyMealBalanceInput(meal: MealTime.dinner, caloriesPerPortion: 378),
      ],
      maximumPortionsByMeal: {
        MealTime.lunch: maximum,
        MealTime.dinner: maximum,
      },
    );

    expect(result.portions[MealTime.lunch], 2.0);
    expect(result.portions[MealTime.dinner], 2.0);
    expect(result.difference, -136);
  });

  test('caps portions by the actual meat or fish weight', () {
    expect(
      DailyMenuBalancer.maximumPortionsForProteinWeight(
        scheduleMaximum: 2,
        proteinGramsPerPortion: 187.5,
      ),
      1.25,
    );
    expect(
      DailyMenuBalancer.maximumPortionsForProteinWeight(
        scheduleMaximum: 2,
        proteinGramsPerPortion: 150,
      ),
      1.5,
    );
    expect(
      DailyMenuBalancer.maximumPortionsForProteinWeight(
        scheduleMaximum: 1.25,
        proteinGramsPerPortion: 100,
      ),
      1.25,
    );
  });
}
