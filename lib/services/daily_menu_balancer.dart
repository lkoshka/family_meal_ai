import 'weekly_meal_plan.dart';

class DailyMealBalanceInput {
  const DailyMealBalanceInput({
    required this.meal,
    required this.caloriesPerPortion,
  });

  final MealTime meal;
  final double caloriesPerPortion;
}

class DailyMealBalanceResult {
  const DailyMealBalanceResult({
    required this.portions,
    required this.totalCalories,
    required this.targetCalories,
  });

  final Map<MealTime, double> portions;
  final double totalCalories;
  final double targetCalories;

  double get difference => totalCalories - targetCalories;
}

class DailyMenuBalancer {
  static const _step = 0.5;
  static const _minimum = 0.5;
  static const _maximum = 6.0;

  static double mealWeight(MealTime meal) => switch (meal) {
    MealTime.breakfast => 0.25,
    MealTime.lunch => 0.30,
    MealTime.dinner => 0.30,
    MealTime.snack => 0.15,
  };

  static DailyMealBalanceResult balance({
    required double targetCalories,
    required Iterable<DailyMealBalanceInput> meals,
  }) {
    if (!targetCalories.isFinite || targetCalories <= 0) {
      throw ArgumentError.value(
        targetCalories,
        'targetCalories',
        'must be finite and positive',
      );
    }
    final items = meals.toList();
    if (items.isEmpty) {
      return DailyMealBalanceResult(
        portions: const {},
        totalCalories: 0,
        targetCalories: targetCalories,
      );
    }
    if (items.map((item) => item.meal).toSet().length != items.length ||
        items.any(
          (item) =>
              !item.caloriesPerPortion.isFinite || item.caloriesPerPortion <= 0,
        )) {
      throw ArgumentError.value(meals, 'meals', 'must be unique and positive');
    }

    final totalWeight = items.fold<double>(
      0,
      (sum, item) => sum + mealWeight(item.meal),
    );
    final portions = <MealTime, double>{};
    for (final item in items) {
      final desired = targetCalories * mealWeight(item.meal) / totalWeight;
      portions[item.meal] = _roundAndClamp(desired / item.caloriesPerPortion);
    }

    // Half-portions cannot always hit the target exactly. Improve the closest
    // deterministic combination without creating unrealistic tiny portions.
    for (var attempt = 0; attempt < 100; attempt++) {
      final current = _total(items, portions);
      final currentError = (current - targetCalories).abs();
      MealTime? bestMeal;
      double? bestValue;
      var bestError = currentError;
      for (final item in items) {
        final value = portions[item.meal]!;
        for (final candidate in [value - _step, value + _step]) {
          if (candidate < _minimum || candidate > _maximum) {
            continue;
          }
          final candidateTotal =
              current + (candidate - value) * item.caloriesPerPortion;
          final candidateError = (candidateTotal - targetCalories).abs();
          if (candidateError + 0.001 < bestError) {
            bestError = candidateError;
            bestMeal = item.meal;
            bestValue = candidate;
          }
        }
      }
      if (bestMeal == null || bestValue == null) {
        break;
      }
      portions[bestMeal] = bestValue;
    }

    return DailyMealBalanceResult(
      portions: Map.unmodifiable(portions),
      totalCalories: _total(items, portions),
      targetCalories: targetCalories,
    );
  }

  static double _roundAndClamp(double value) {
    final rounded = (value / _step).round() * _step;
    return rounded.clamp(_minimum, _maximum).toDouble();
  }

  static double _total(
    Iterable<DailyMealBalanceInput> items,
    Map<MealTime, double> portions,
  ) => items.fold(
    0,
    (sum, item) => sum + item.caloriesPerPortion * (portions[item.meal] ?? 0),
  );
}
