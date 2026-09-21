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
}
