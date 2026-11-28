import 'package:family_meal_ai/services/weekly_auto_planner.dart';
import 'package:family_meal_ai/services/weekly_meal_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('meal schedule persists disabled meals and defaults new members', () {
    final schedule = WeeklyMealSchedule({
      1: {MealTime.lunch, MealTime.dinner},
      2: MealTime.values.toSet(),
    });
    final restored = WeeklyMealSchedule.decode(schedule.encode(), [1, 2, 3]);
    expect(restored.enabled(1, MealTime.breakfast), isFalse);
    expect(restored.enabled(1, MealTime.dinner), isTrue);
    expect(restored.enabled(3, MealTime.breakfast), isTrue);
    expect(restored.anyoneEnabled([1], MealTime.snack), isFalse);
    expect(restored.anyoneEnabled([1, 2], MealTime.snack), isTrue);
  });

  test('favourite ingredients increase auto-selection score', () {
    const favourite = AutoRecipeCandidate(
      id: 1,
      name: 'Курица с овощами',
      likedMatches: 2,
      prepMinutes: 40,
    );
    const neutral = AutoRecipeCandidate(
      id: 2,
      name: 'Рыба с овощами',
      likedMatches: 0,
      prepMinutes: 30,
    );
    final selected = SmartWeeklyMenuSelector.choose(
      meal: MealTime.dinner,
      candidates: const [neutral, favourite],
      usage: const {},
    );
    expect(selected.id, 1);
  });

  test('variety penalty prevents immediate and frequent repetition', () {
    const first = AutoRecipeCandidate(
      id: 1,
      name: 'Курица с овощами',
      likedMatches: 1,
    );
    const second = AutoRecipeCandidate(
      id: 2,
      name: 'Рыба с овощами',
      likedMatches: 0,
    );
    final selected = SmartWeeklyMenuSelector.choose(
      meal: MealTime.dinner,
      candidates: const [first, second],
      usage: const {1: 2},
      previousRecipeId: 1,
    );
    expect(selected.id, 2);
  });

  test('breakfast and snack suitability affects otherwise equal recipes', () {
    const omelette = AutoRecipeCandidate(
      id: 1,
      name: 'Омлет со шпинатом',
      likedMatches: 0,
      prepMinutes: 20,
    );
    const soup = AutoRecipeCandidate(
      id: 2,
      name: 'Куриный суп',
      likedMatches: 0,
      prepMinutes: 20,
    );
    const salad = AutoRecipeCandidate(
      id: 3,
      name: 'Салат с яблоком',
      likedMatches: 0,
      prepMinutes: 10,
    );
    expect(
      SmartWeeklyMenuSelector.choose(
        meal: MealTime.breakfast,
        candidates: const [soup, omelette],
        usage: const {},
      ).id,
      1,
    );
    expect(
      SmartWeeklyMenuSelector.choose(
        meal: MealTime.snack,
        candidates: const [soup, salad],
        usage: const {},
      ).id,
      3,
    );
  });

  test('manual recommendation ranking uses the same deterministic score', () {
    const favourite = AutoRecipeCandidate(
      id: 1,
      name: 'Омлет с любимым сыром',
      likedMatches: 2,
    );
    const repeated = AutoRecipeCandidate(
      id: 2,
      name: 'Омлет с овощами',
      likedMatches: 0,
    );
    const unsuitable = AutoRecipeCandidate(
      id: 3,
      name: 'Куриный суп',
      likedMatches: 0,
    );
    final ranked = SmartWeeklyMenuSelector.rank(
      meal: MealTime.breakfast,
      candidates: const [repeated, unsuitable, favourite],
      usage: const {2: 1},
      previousRecipeId: 2,
    );
    expect(ranked.map((item) => item.id), [1, 3, 2]);
  });

  test('meal suitability can be used as a strict auto-fill filter', () {
    const breakfast = AutoRecipeCandidate(
      id: 1,
      name: 'Яичница с грибами',
      likedMatches: 0,
    );
    const dinner = AutoRecipeCandidate(
      id: 2,
      name: 'Говядина с грибами',
      likedMatches: 3,
    );
    final suitable = [breakfast, dinner]
        .where(
          (candidate) => SmartWeeklyMenuSelector.isSuitableForMeal(
            candidate.name,
            MealTime.breakfast,
          ),
        )
        .toList();

    expect(
      SmartWeeklyMenuSelector.choose(
        meal: MealTime.breakfast,
        candidates: suitable,
        usage: const {},
      ).id,
      1,
    );
    expect(
      SmartWeeklyMenuSelector.isSuitableForMeal(
        dinner.name,
        MealTime.breakfast,
      ),
      isFalse,
    );
    expect(
      SmartWeeklyMenuSelector.isSuitableForMeal(
        'Салат с тунцом',
        MealTime.lunch,
      ),
      isTrue,
    );
    expect(
      SmartWeeklyMenuSelector.isSuitableForMeal(
        'Салат с тунцом и яйцом',
        MealTime.snack,
      ),
      isFalse,
    );
  });

  test('snack is shown before dinner without changing stored meal order', () {
    expect(MealTime.dailyOrder, [
      MealTime.breakfast,
      MealTime.lunch,
      MealTime.snack,
      MealTime.dinner,
    ]);
    expect(MealTime.dinner.index, 2);
    expect(MealTime.snack.index, 3);
  });

  test('recipe repeats are allowed when no candidate is under the limit', () {
    const candidates = [
      AutoRecipeCandidate(id: 1, name: 'Куриный суп', likedMatches: 0),
      AutoRecipeCandidate(id: 2, name: 'Рыба с овощами', likedMatches: 0),
    ];
    expect(
      SmartWeeklyMenuSelector.preferWithinWeeklyLimit(candidates, {1: 4}),
      [candidates.last],
    );
    expect(
      SmartWeeklyMenuSelector.preferWithinWeeklyLimit(candidates, {1: 4, 2: 4}),
      candidates,
    );
  });

  test('recognizes side dishes and limits additions per meal', () {
    expect(SmartWeeklyMenuSelector.isStarchAddition('Рис сухой'), isTrue);
    expect(SmartWeeklyMenuSelector.isStarchAddition('Паста сухая'), isTrue);
    expect(SmartWeeklyMenuSelector.isStarchAddition('Авокадо'), isFalse);
    expect(
      SmartWeeklyMenuSelector.maximumPersonalAdditions(MealTime.breakfast),
      1,
    );
    expect(
      SmartWeeklyMenuSelector.maximumPersonalAdditions(MealTime.dinner),
      3,
    );
    expect(
      SmartWeeklyMenuSelector.maximumPersonalAdditions(
        MealTime.dinner,
        enabledMeals: 2,
      ),
      4,
    );
  });

  test('addition score distributes extras before stacking one meal', () {
    final emptyMeal = SmartWeeklyMenuSelector.additionScore(
      remainingCalories: 600,
      candidateCalories: 250,
      targetCalories: 2000,
      additionsAlreadyInMeal: 0,
      weeklyUseCount: 0,
    );
    final occupiedMeal = SmartWeeklyMenuSelector.additionScore(
      remainingCalories: 600,
      candidateCalories: 300,
      targetCalories: 2000,
      additionsAlreadyInMeal: 1,
      weeklyUseCount: 0,
    );
    expect(emptyMeal, lessThan(occupiedMeal));
  });

  test(
    'keto additions use practical food rules instead of total carbs only',
    () {
      expect(
        SmartWeeklyMenuSelector.isAdditionAllowedForDiet(
          productName: 'Миндаль',
          carbsPer100g: 21.55,
          dietType: 'keto',
        ),
        isTrue,
      );
      expect(
        SmartWeeklyMenuSelector.isAdditionAllowedForDiet(
          productName: 'Авокадо',
          carbsPer100g: 8.53,
          dietType: 'keto',
        ),
        isTrue,
      );
      expect(
        SmartWeeklyMenuSelector.isAdditionAllowedForDiet(
          productName: 'Рис сухой',
          carbsPer100g: 79,
          dietType: 'keto',
        ),
        isFalse,
      );
    },
  );

  test('weekly recipe limit prevents a third automatic repetition', () {
    expect(SmartWeeklyMenuSelector.belowWeeklyRecipeLimit(0), isTrue);
    expect(SmartWeeklyMenuSelector.belowWeeklyRecipeLimit(1), isTrue);
    expect(SmartWeeklyMenuSelector.belowWeeklyRecipeLimit(2), isFalse);
  });

  test('weekly recipe limit adapts to the available variety', () {
    expect(SmartWeeklyMenuSelector.maximumWeeklyRecipeUses(1), 7);
    expect(SmartWeeklyMenuSelector.maximumWeeklyRecipeUses(2), 4);
    expect(SmartWeeklyMenuSelector.maximumWeeklyRecipeUses(3), 3);
    expect(SmartWeeklyMenuSelector.maximumWeeklyRecipeUses(4), 2);
    expect(SmartWeeklyMenuSelector.maximumWeeklyRecipeUses(8), 2);
  });

  test('personal calorie additions have a weekly repetition cap', () {
    expect(SmartWeeklyMenuSelector.maximumWeeklyAdditionUses, 7);
  });

  test('main meals prefer a different protein on the same day', () {
    const beef = AutoRecipeCandidate(
      id: 1,
      name: 'Говядина с грибами',
      likedMatches: 0,
    );
    const salmon = AutoRecipeCandidate(
      id: 2,
      name: 'Лосось с овощами',
      likedMatches: 0,
    );

    expect(
      SmartWeeklyMenuSelector.preferUnusedDailyProtein(
        const [beef, salmon],
        const {'beef'},
      ).map((item) => item.id),
      [2],
    );
    expect(
      SmartWeeklyMenuSelector.preferUnusedDailyProtein(
        const [beef],
        const {'beef'},
      ).map((item) => item.id),
      [1],
    );
  });

  test('daily protein variety also sees egg and fish in mixed recipes', () {
    const tunaEgg = AutoRecipeCandidate(
      id: 3,
      name: 'Салат с тунцом и яйцом',
      likedMatches: 0,
    );
    const avocadoSalad = AutoRecipeCandidate(
      id: 4,
      name: 'Салат с авокадо и томатами',
      likedMatches: 0,
    );

    expect(SmartWeeklyMenuSelector.proteinGroups(tunaEgg.name), {
      'fish',
      'egg',
    });
    expect(
      SmartWeeklyMenuSelector.preferUnusedDailyProtein(
        const [tunaEgg, avocadoSalad],
        const {'fish'},
      ).map((item) => item.id),
      [4],
    );
  });

  test('recognizes primary protein groups and applies a weekly cap', () {
    expect(
      SmartWeeklyMenuSelector.primaryProteinGroup('Говядина с томатами'),
      'beef',
    );
    expect(
      SmartWeeklyMenuSelector.primaryProteinGroup('Индейка со шпинатом'),
      'turkey',
    );
    expect(
      SmartWeeklyMenuSelector.primaryProteinGroup('Лосось с овощами'),
      'fish',
    );
    expect(
      SmartWeeklyMenuSelector.belowWeeklyPrimaryProteinLimit(
        'Говядина с грибами',
        const {'beef': 3},
      ),
      isTrue,
    );
    expect(
      SmartWeeklyMenuSelector.belowWeeklyPrimaryProteinLimit(
        'Говядина с грибами',
        const {'beef': 4},
      ),
      isFalse,
    );
  });

  test('main meal ranking prefers a less repeated protein family', () {
    const beef = AutoRecipeCandidate(
      id: 1,
      name: 'Говядина с кабачком',
      likedMatches: 0,
    );
    const turkey = AutoRecipeCandidate(
      id: 2,
      name: 'Индейка с кабачком',
      likedMatches: 0,
    );
    final selected = SmartWeeklyMenuSelector.choose(
      meal: MealTime.dinner,
      candidates: const [beef, turkey],
      usage: const {},
      proteinUsage: const {'beef': 2},
    );
    expect(selected.id, 2);
  });
}
