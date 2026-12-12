import 'dart:convert';

import 'weekly_meal_plan.dart';

class WeeklyMealSchedule {
  WeeklyMealSchedule(Map<int, Set<MealTime>> mealsByMember)
    : mealsByMember = {
        for (final entry in mealsByMember.entries) entry.key: {...entry.value},
      };

  final Map<int, Set<MealTime>> mealsByMember;

  static String storageKey(int familyId) => 'weekly_meal_schedule_v1_$familyId';

  factory WeeklyMealSchedule.defaults(Iterable<int> memberIds) =>
      WeeklyMealSchedule({
        for (final id in memberIds) id: MealTime.values.toSet(),
      });

  bool enabled(int memberId, MealTime meal) =>
      mealsByMember[memberId]?.contains(meal) ?? true;

  bool anyoneEnabled(Iterable<int> memberIds, MealTime meal) =>
      memberIds.any((id) => enabled(id, meal));

  String encode() => jsonEncode({
    for (final entry in mealsByMember.entries)
      '${entry.key}': entry.value.map((meal) => meal.name).toList()..sort(),
  });

  factory WeeklyMealSchedule.decode(String value, Iterable<int> memberIds) {
    final decoded = jsonDecode(value);
    if (decoded is! Map) {
      throw const FormatException('Invalid meal schedule.');
    }
    final result = <int, Set<MealTime>>{};
    for (final id in memberIds) {
      final saved = decoded['$id'];
      if (saved == null) {
        result[id] = MealTime.values.toSet();
        continue;
      }
      if (saved is! List) {
        throw const FormatException('Invalid member meal schedule.');
      }
      final meals = <MealTime>{};
      for (final name in saved) {
        final matches = MealTime.values.where((meal) => meal.name == name);
        if (matches.isEmpty) {
          throw const FormatException('Unknown meal in schedule.');
        }
        meals.add(matches.first);
      }
      result[id] = meals;
    }
    return WeeklyMealSchedule(result);
  }
}

class AutoRecipeCandidate {
  const AutoRecipeCandidate({
    required this.id,
    required this.name,
    required this.likedMatches,
    this.prepMinutes,
  });

  final int id;
  final String name;
  final int likedMatches;
  final int? prepMinutes;
}

/// Deterministic scoring: preferences first, then variety and meal suitability.
class SmartWeeklyMenuSelector {
  static final RegExp _starchAddition = RegExp(
    r'рис|греч|паста|макарон|картоф|булгур|кускус|киноа',
  );

  static bool isSuitableForMeal(String recipeName, MealTime meal) {
    final name = recipeName.toLowerCase();
    final breakfast = RegExp(
      r'омлет|яичниц|шакшук|каша|йогурт|творог|олад|сырник|блин|вафл',
    );
    final snack = RegExp(
      r'^(греческий йогурт без сахара|миндаль|яблоко|малина|'
      r'йогурт с малиной|салат с яблоком|клубника|голубика|груша|киви|'
      r'грецкие орехи|фисташки|тыквенные семечки|творог|яйцо вкрутую|авокадо)$',
    );
    return switch (meal) {
      MealTime.breakfast => breakfast.hasMatch(name),
      MealTime.snack => snack.hasMatch(name),
      MealTime.lunch ||
      MealTime.dinner => !breakfast.hasMatch(name) && !snack.hasMatch(name),
    };
  }

  static bool isStarchAddition(String productName) =>
      _starchAddition.hasMatch(productName.toLowerCase());

  static bool isAdditionAllowedForDiet({
    required String productName,
    required double carbsPer100g,
    required String? dietType,
  }) {
    if (dietType != 'keto') {
      return true;
    }
    final name = productName.toLowerCase();
    // USDA exposes total carbohydrates here. Nuts include fibre, so their
    // total value alone must not incorrectly exclude a normal keto portion.
    if (RegExp(r'миндаль|орех').hasMatch(name)) {
      return true;
    }
    return carbsPer100g <= 12 && !isStarchAddition(productName);
  }

  static int maximumPersonalAdditions(MealTime meal, {int enabledMeals = 4}) =>
      switch (meal) {
        MealTime.breakfast || MealTime.snack => 1,
        // A person who skips breakfast or snacks may need several modest sides
        // with a main meal. This is preferable to doubling every recipe
        // ingredient, especially the meat or fish.
        MealTime.lunch || MealTime.dinner => enabledMeals <= 2 ? 4 : 3,
      };

  static bool belowWeeklyRecipeLimit(int useCount, {int maximum = 2}) {
    if (useCount < 0 || maximum < 1) {
      throw ArgumentError(
        'Recipe use counts must be non-negative and limits positive.',
      );
    }
    return useCount < maximum;
  }

  static int maximumWeeklyRecipeUses(int candidateCount) {
    if (candidateCount < 1) {
      throw ArgumentError.value(candidateCount, 'candidateCount');
    }
    final uses = (7 / candidateCount).ceil();
    return uses < 2 ? 2 : uses;
  }

  static List<AutoRecipeCandidate> preferWithinWeeklyLimit(
    List<AutoRecipeCandidate> candidates,
    Map<int, int> usage,
  ) {
    if (candidates.isEmpty) return candidates;
    final limit = maximumWeeklyRecipeUses(candidates.length);
    final withinLimit = candidates
        .where((recipe) => belowWeeklyRecipeLimit(
          usage[recipe.id] ?? 0,
          maximum: limit,
        ))
        .toList();
    return withinLimit.isEmpty ? candidates : withinLimit;
  }

  // An addition can appear at most once per day. Seven therefore permits a
  // useful fallback on every day without ever repeating it in two meals on
  // the same day. Repetition remains a soft penalty in [additionScore].
  static const maximumWeeklyAdditionUses = 7;

  /// Main lunch/dinner proteins should rotate across the week instead of
  /// letting one broad family (for example beef) occupy most main meals.
  static const maximumWeeklyPrimaryProteinUses = 4;

  static String? primaryProteinGroup(String recipeName) {
    final name = recipeName.toLowerCase();
    if (RegExp(r'говядин|телятин').hasMatch(name)) {
      return 'beef';
    }
    if (RegExp(r'индейк').hasMatch(name)) {
      return 'turkey';
    }
    if (RegExp(r'куриц|курин|цыпл').hasMatch(name)) {
      return 'chicken';
    }
    if (RegExp(r'свинин|бекон|ветчин').hasMatch(name)) {
      return 'pork';
    }
    if (RegExp(r'лосос|тунц|рыб|треск|кревет|морепродукт').hasMatch(name)) {
      return 'fish';
    }
    return null;
  }

  static Set<String> proteinGroups(String recipeName) {
    final name = recipeName.toLowerCase();
    final groups = <String>{};
    if (RegExp(r'говядин|телятин').hasMatch(name)) groups.add('beef');
    if (RegExp(r'индейк').hasMatch(name)) groups.add('turkey');
    if (RegExp(r'куриц|курин|цыпл').hasMatch(name)) groups.add('chicken');
    if (RegExp(r'свинин|бекон|ветчин').hasMatch(name)) groups.add('pork');
    if (RegExp(r'лосос|тунц|рыб|треск|кревет|морепродукт').hasMatch(name)) {
      groups.add('fish');
    }
    if (RegExp(r'яйц').hasMatch(name)) groups.add('egg');
    return groups;
  }

  /// Avoids serving the same main protein twice on one day when another
  /// compatible option exists. If restrictions leave no alternative, the
  /// original candidates are returned so the meal is not left empty.
  static List<AutoRecipeCandidate> preferUnusedDailyProtein(
    Iterable<AutoRecipeCandidate> candidates,
    Set<String> usedProteinGroups,
  ) {
    final all = candidates.toList();
    final alternatives = all.where((candidate) {
      final groups = proteinGroups(candidate.name);
      return groups.intersection(usedProteinGroups).isEmpty;
    }).toList();
    return alternatives.isEmpty ? all : alternatives;
  }

  static bool belowWeeklyPrimaryProteinLimit(
    String recipeName,
    Map<String, int> proteinUsage,
  ) {
    final group = primaryProteinGroup(recipeName);
    return group == null ||
        (proteinUsage[group] ?? 0) < maximumWeeklyPrimaryProteinUses;
  }

  /// Lower is better. Filling a meal that has no addition yet is preferred,
  /// while frequent use of the same product over the week is discouraged.
  static double additionScore({
    required double remainingCalories,
    required double candidateCalories,
    required double targetCalories,
    required int additionsAlreadyInMeal,
    required int weeklyUseCount,
  }) {
    return (remainingCalories - candidateCalories).abs() +
        additionsAlreadyInMeal * targetCalories * 0.45 +
        weeklyUseCount * targetCalories * 0.06;
  }

  static List<AutoRecipeCandidate> rank({
    required MealTime meal,
    required Iterable<AutoRecipeCandidate> candidates,
    required Map<int, int> usage,
    Map<String, int> proteinUsage = const {},
    int? previousRecipeId,
  }) {
    final ranked = candidates.toList()
      ..sort((left, right) {
        final scoreCompare =
            scoreFor(
              right,
              meal: meal,
              usage: usage,
              proteinUsage: proteinUsage,
              previousRecipeId: previousRecipeId,
            ).compareTo(
              scoreFor(
                left,
                meal: meal,
                usage: usage,
                proteinUsage: proteinUsage,
                previousRecipeId: previousRecipeId,
              ),
            );
        if (scoreCompare != 0) {
          return scoreCompare;
        }
        final nameCompare = left.name.compareTo(right.name);
        return nameCompare != 0 ? nameCompare : left.id.compareTo(right.id);
      });
    return ranked;
  }

  static AutoRecipeCandidate choose({
    required MealTime meal,
    required List<AutoRecipeCandidate> candidates,
    required Map<int, int> usage,
    Map<String, int> proteinUsage = const {},
    int? previousRecipeId,
  }) {
    if (candidates.isEmpty) {
      throw ArgumentError.value(candidates, 'candidates', 'must not be empty');
    }
    final ranked = rank(
      meal: meal,
      candidates: candidates,
      usage: usage,
      proteinUsage: proteinUsage,
      previousRecipeId: previousRecipeId,
    );
    return ranked.first;
  }

  static int scoreFor(
    AutoRecipeCandidate item, {
    required MealTime meal,
    required Map<int, int> usage,
    Map<String, int> proteinUsage = const {},
    required int? previousRecipeId,
  }) {
    var score = item.likedMatches * 30;
    score -= (usage[item.id] ?? 0) * 40;
    final proteinGroup = primaryProteinGroup(item.name);
    if (meal == MealTime.lunch || meal == MealTime.dinner) {
      score -= (proteinUsage[proteinGroup] ?? 0) * 18;
    }
    if (item.id == previousRecipeId) {
      score -= 80;
    }
    final suitable = isSuitableForMeal(item.name, meal);
    switch (meal) {
      case MealTime.breakfast:
        score += suitable ? 50 : -20;
        break;
      case MealTime.snack:
        score += suitable ? 45 : -15;
        if ((item.prepMinutes ?? 999) <= 20) {
          score += 10;
        }
        break;
      case MealTime.lunch:
      case MealTime.dinner:
        score += suitable ? 15 : -30;
        break;
    }
    return score;
  }
}
