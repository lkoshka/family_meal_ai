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
  static List<AutoRecipeCandidate> rank({
    required MealTime meal,
    required Iterable<AutoRecipeCandidate> candidates,
    required Map<int, int> usage,
    int? previousRecipeId,
  }) {
    final ranked = candidates.toList()
      ..sort((left, right) {
        final scoreCompare =
            scoreFor(
              right,
              meal: meal,
              usage: usage,
              previousRecipeId: previousRecipeId,
            ).compareTo(
              scoreFor(
                left,
                meal: meal,
                usage: usage,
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
    int? previousRecipeId,
  }) {
    if (candidates.isEmpty) {
      throw ArgumentError.value(candidates, 'candidates', 'must not be empty');
    }
    final ranked = rank(
      meal: meal,
      candidates: candidates,
      usage: usage,
      previousRecipeId: previousRecipeId,
    );
    return ranked.first;
  }

  static int scoreFor(
    AutoRecipeCandidate item, {
    required MealTime meal,
    required Map<int, int> usage,
    required int? previousRecipeId,
  }) {
    final name = item.name.toLowerCase();
    var score = item.likedMatches * 30;
    score -= (usage[item.id] ?? 0) * 40;
    if (item.id == previousRecipeId) {
      score -= 80;
    }
    final breakfast = RegExp(r'омлет|яичниц|каша|йогурт|творог|блин|вафл');
    final snack = RegExp(r'салат|йогурт|творог|яблок|банан|орех');
    switch (meal) {
      case MealTime.breakfast:
        score += breakfast.hasMatch(name) ? 50 : -20;
        break;
      case MealTime.snack:
        score += snack.hasMatch(name) ? 45 : -15;
        if ((item.prepMinutes ?? 999) <= 20) {
          score += 10;
        }
        break;
      case MealTime.lunch:
      case MealTime.dinner:
        score += breakfast.hasMatch(name) ? -30 : 15;
        break;
    }
    return score;
  }
}
