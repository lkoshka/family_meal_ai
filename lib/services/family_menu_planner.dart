import '../database/app_database.dart';
import 'nutrition_calculator.dart';

class FamilyMealPortion {
  final int memberId;
  final String memberName;

  final double calories;
  final double proteinGrams;
  final double fatGrams;
  final double carbsGrams;

  final double portionFactor;

  const FamilyMealPortion({
    required this.memberId,
    required this.memberName,
    required this.calories,
    required this.proteinGrams,
    required this.fatGrams,
    required this.carbsGrams,
    required this.portionFactor,
  });
}

class FamilyMealPlan {
  final List<FamilyMealPortion> portions;

  const FamilyMealPlan({required this.portions});
}

class FamilyMenuPlanner {
  static FamilyMealPlan createMealPlan({
    required List<FamilyMember> members,
    double mealShare = 0.30,
  }) {
    if (members.isEmpty) {
      return const FamilyMealPlan(portions: []);
    }

    final targets = <FamilyMember, NutritionTargets>{};

    for (final member in members) {
      try {
        targets[member] = NutritionCalculator.calculate(member);
      } on ArgumentError {
        // A newly added family member may not have a completed profile yet.
        // Completed profiles must remain usable while that questionnaire is
        // being filled in.
        continue;
      }
    }

    if (targets.isEmpty) {
      return const FamilyMealPlan(portions: []);
    }

    final averageCalories =
        targets.values
            .map((target) => target.calories)
            .reduce((a, b) => a + b) /
        targets.length;

    final portions = <FamilyMealPortion>[];

    for (final entry in targets.entries) {
      final member = entry.key;
      final target = entry.value;

      final mealCalories = target.calories * mealShare;
      final mealProtein = target.proteinGrams * mealShare;
      final mealFat = target.fatGrams * mealShare;
      final mealCarbs = target.carbsGrams * mealShare;

      final portionFactor = target.calories / averageCalories;

      portions.add(
        FamilyMealPortion(
          memberId: member.id,
          memberName: member.name,
          calories: mealCalories,
          proteinGrams: mealProtein,
          fatGrams: mealFat,
          carbsGrams: mealCarbs,
          portionFactor: portionFactor,
        ),
      );
    }

    return FamilyMealPlan(portions: portions);
  }
}
