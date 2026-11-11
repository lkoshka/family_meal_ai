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

class DailyMemberBalanceProfile {
  const DailyMemberBalanceProfile({
    required this.memberId,
    required this.targetCalories,
    required this.caloriesPerPortion,
  });

  final int memberId;
  final double targetCalories;
  final Map<MealTime, double> caloriesPerPortion;
}

class DailyMealReplacementOption {
  const DailyMealReplacementOption({
    required this.meal,
    required this.recipeId,
    required this.caloriesPerPortionByMember,
  });

  final MealTime meal;
  final int recipeId;
  final Map<int, double> caloriesPerPortionByMember;
}

class DailyMealReplacementDecision {
  const DailyMealReplacementDecision({
    required this.option,
    required this.balances,
  });

  final DailyMealReplacementOption option;
  final Map<int, DailyMealBalanceResult> balances;
}

class DailyMenuBalancer {
  static const _step = 0.25;
  static const _minimum = 0.5;

  static double maximumPortions(MealTime meal) => switch (meal) {
    MealTime.breakfast => 1.0,
    // A portion scales every recipe ingredient, including the main protein.
    // Keep a standard plate within a realistic range and let the caller close
    // a remaining calorie gap with a better recipe or a separate addition.
    MealTime.lunch || MealTime.dinner => 1.25,
    MealTime.snack => 1.0,
  };

  static double maximumPortionsForSchedule(
    MealTime meal, {
    required int enabledMeals,
  }) {
    if (enabledMeals <= 2 &&
        (meal == MealTime.lunch || meal == MealTime.dinner)) {
      return 2.0;
    }
    return maximumPortions(meal);
  }

  static double maximumPortionsForProteinWeight({
    required double scheduleMaximum,
    required double proteinGramsPerPortion,
    double maximumProteinGrams = 250,
  }) {
    if (!scheduleMaximum.isFinite || scheduleMaximum < _minimum) {
      throw ArgumentError.value(scheduleMaximum, 'scheduleMaximum');
    }
    if (!proteinGramsPerPortion.isFinite || proteinGramsPerPortion <= 0) {
      throw ArgumentError.value(
        proteinGramsPerPortion,
        'proteinGramsPerPortion',
      );
    }
    if (!maximumProteinGrams.isFinite || maximumProteinGrams <= 0) {
      throw ArgumentError.value(maximumProteinGrams, 'maximumProteinGrams');
    }
    final weightMaximum = maximumProteinGrams / proteinGramsPerPortion;
    final stepped = (weightMaximum / _step).floor() * _step;
    return stepped.clamp(_minimum, scheduleMaximum).toDouble();
  }

  static double mealWeight(MealTime meal) => switch (meal) {
    MealTime.breakfast => 0.25,
    MealTime.lunch => 0.30,
    MealTime.dinner => 0.30,
    MealTime.snack => 0.15,
  };

  static DailyMealBalanceResult balance({
    required double targetCalories,
    required Iterable<DailyMealBalanceInput> meals,
    Map<MealTime, double> maximumPortionsByMeal = const {},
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
    if (maximumPortionsByMeal.values.any(
      (value) => !value.isFinite || value < _minimum,
    )) {
      throw ArgumentError.value(
        maximumPortionsByMeal,
        'maximumPortionsByMeal',
        'must contain finite values of at least one half',
      );
    }

    double maximumFor(MealTime meal) =>
        maximumPortionsByMeal[meal] ?? maximumPortions(meal);

    final totalWeight = items.fold<double>(
      0,
      (sum, item) => sum + mealWeight(item.meal),
    );
    final initial = <MealTime, double>{};
    for (final item in items) {
      final desired = targetCalories * mealWeight(item.meal) / totalWeight;
      initial[item.meal] = _roundAndClamp(
        desired / item.caloriesPerPortion,
        maximumFor(item.meal),
      );
    }

    // There are at most four meals and only a few realistic half-serving
    // values for each one.
    // Checking every combination is cheap and avoids the local minima that a
    // greedy one-step adjustment can leave hundreds of calories from target.
    var bestPortions = {...initial};
    var bestTotalError = (_total(items, bestPortions) - targetCalories).abs();
    var bestDistributionError = _distributionError(
      items,
      bestPortions,
      targetCalories,
      totalWeight,
    );
    final candidate = <MealTime, double>{};

    void search(int index) {
      if (index == items.length) {
        final totalError = (_total(items, candidate) - targetCalories).abs();
        final distributionError = _distributionError(
          items,
          candidate,
          targetCalories,
          totalWeight,
        );
        if (totalError + 0.001 < bestTotalError ||
            (totalError <= bestTotalError + 0.001 &&
                distributionError + 0.001 < bestDistributionError)) {
          bestTotalError = totalError;
          bestDistributionError = distributionError;
          bestPortions = {...candidate};
        }
        return;
      }
      final meal = items[index].meal;
      for (var value = _minimum; value <= maximumFor(meal); value += _step) {
        candidate[meal] = value;
        search(index + 1);
      }
    }

    search(0);

    return DailyMealBalanceResult(
      portions: Map.unmodifiable(bestPortions),
      totalCalories: _total(items, bestPortions),
      targetCalories: targetCalories,
    );
  }

  static DailyMealReplacementDecision? chooseReplacement({
    required Iterable<DailyMemberBalanceProfile> profiles,
    required Iterable<DailyMealReplacementOption> options,
    double deficitTolerance = 0.10,
  }) {
    final people = profiles.toList();
    if (people.isEmpty) {
      return null;
    }
    final baseline = _balanceProfiles(people);
    if (!baseline.values.any(
      (result) => result.difference < -result.targetCalories * deficitTolerance,
    )) {
      return null;
    }
    var bestBalances = baseline;
    var bestQuality = _quality(baseline);
    DailyMealReplacementOption? bestOption;
    for (final option in options) {
      final changed = <DailyMemberBalanceProfile>[];
      var valid = true;
      for (final person in people) {
        final calories = {...person.caloriesPerPortion};
        if (calories.containsKey(option.meal)) {
          final replacement =
              option.caloriesPerPortionByMember[person.memberId];
          if (replacement == null ||
              !replacement.isFinite ||
              replacement <= 0) {
            valid = false;
            break;
          }
          calories[option.meal] = replacement;
        }
        changed.add(
          DailyMemberBalanceProfile(
            memberId: person.memberId,
            targetCalories: person.targetCalories,
            caloriesPerPortion: calories,
          ),
        );
      }
      if (!valid) {
        continue;
      }
      final balances = _balanceProfiles(changed);
      final quality = _quality(balances);
      if (_betterQuality(quality, bestQuality)) {
        bestQuality = quality;
        bestBalances = balances;
        bestOption = option;
      }
    }
    if (bestOption == null) {
      return null;
    }
    return DailyMealReplacementDecision(
      option: bestOption,
      balances: Map.unmodifiable(bestBalances),
    );
  }

  static double _roundAndClamp(double value, double maximum) {
    final rounded = (value / _step).round() * _step;
    return rounded.clamp(_minimum, maximum).toDouble();
  }

  static double _total(
    Iterable<DailyMealBalanceInput> items,
    Map<MealTime, double> portions,
  ) => items.fold(
    0,
    (sum, item) => sum + item.caloriesPerPortion * (portions[item.meal] ?? 0),
  );

  static double _distributionError(
    Iterable<DailyMealBalanceInput> items,
    Map<MealTime, double> portions,
    double targetCalories,
    double totalWeight,
  ) => items.fold(0, (sum, item) {
    final desired = targetCalories * mealWeight(item.meal) / totalWeight;
    final actual = item.caloriesPerPortion * (portions[item.meal] ?? 0);
    return sum + (actual - desired).abs();
  });

  static Map<int, DailyMealBalanceResult> _balanceProfiles(
    Iterable<DailyMemberBalanceProfile> profiles,
  ) => {
    for (final person in profiles)
      person.memberId: balance(
        targetCalories: person.targetCalories,
        meals: [
          for (final meal in person.caloriesPerPortion.entries)
            DailyMealBalanceInput(
              meal: meal.key,
              caloriesPerPortion: meal.value,
            ),
        ],
      ),
  };

  static ({double maximum, double total}) _quality(
    Map<int, DailyMealBalanceResult> balances,
  ) {
    var maximum = 0.0;
    var total = 0.0;
    for (final result in balances.values) {
      final error = result.difference.abs() / result.targetCalories;
      if (error > maximum) {
        maximum = error;
      }
      total += error;
    }
    return (maximum: maximum, total: total);
  }

  static bool _betterQuality(
    ({double maximum, double total}) candidate,
    ({double maximum, double total}) current,
  ) =>
      candidate.maximum + 0.0001 < current.maximum ||
      ((candidate.maximum - current.maximum).abs() <= 0.0001 &&
          candidate.total + 0.0001 < current.total);
}
