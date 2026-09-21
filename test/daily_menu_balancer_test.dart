import 'package:family_meal_ai/services/daily_menu_balancer.dart';
import 'package:family_meal_ai/services/weekly_meal_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('balances a complete day to the calorie target', () {
    final result = DailyMenuBalancer.balance(
      targetCalories: 2000,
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
    expect(result.portions[MealTime.lunch], 1.5);
    expect(result.portions[MealTime.dinner], 1);
    expect(result.portions[MealTime.snack], 1);
    expect(result.totalCalories, 2000);
    expect(result.difference, 0);
  });

  test('normalizes meal shares when breakfast is disabled', () {
    final result = DailyMenuBalancer.balance(
      targetCalories: 1800,
      meals: const [
        DailyMealBalanceInput(meal: MealTime.lunch, caloriesPerPortion: 450),
        DailyMealBalanceInput(meal: MealTime.dinner, caloriesPerPortion: 450),
        DailyMealBalanceInput(meal: MealTime.snack, caloriesPerPortion: 300),
      ],
    );

    expect(result.portions, isNot(contains(MealTime.breakfast)));
    expect(result.totalCalories, 1800);
  });

  test('uses a smaller portion for a higher-calorie recipe', () {
    final result = DailyMenuBalancer.balance(
      targetCalories: 2000,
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
    expect(result.totalCalories, 2000);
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
}
