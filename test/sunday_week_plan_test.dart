import 'package:family_meal_ai/services/weekly_meal_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Sunday starts the week and Saturday ends it across a year boundary', () {
    final sunday = DateTime(2026, 12, 27);
    for (final date in [sunday, DateTime(2027, 1, 2, 23)]) {
      expect(
        WeeklyMealPlan.weekStart(date, firstWeekday: DateTime.sunday),
        sunday,
      );
    }
    expect(
      WeeklyMealPlan.weekStart(
        DateTime(2027, 1, 3),
        firstWeekday: DateTime.sunday,
      ),
      DateTime(2027, 1, 3),
    );
  });

  test('saved meals retain calendar dates when combining two Monday weeks', () {
    WeeklyMealEntry meal(int day, int recipeId) => WeeklyMealEntry(
      day: day,
      meal: MealTime.dinner,
      recipeId: recipeId,
      portions: {1: 1.5},
      memberAdditions: {
        1: [const PersonalMealAddition(name: 'Перец', grams: 30)],
      },
    );

    final sunday = DateTime(2026, 12, 27);
    final previous = WeeklyMealPlan(
      monday: DateTime(2026, 12, 21),
      entries: [meal(5, 1), meal(6, 2)],
    );
    final following = WeeklyMealPlan(
      monday: DateTime(2026, 12, 28),
      entries: [meal(0, 3), meal(5, 4), meal(6, 5)],
    );

    final migrated = WeeklyMealPlan.fromMondayWeeks(
      sunday,
      previousWeek: previous.encode(),
      followingWeek: following.encode(),
    );
    final restored = WeeklyMealPlan.decode(migrated.encode(), sunday);
    expect(restored.entries.map((entry) => entry.day), [0, 1, 6]);
    expect(restored.entries.map((entry) => entry.recipeId), [2, 3, 4]);
    expect(restored.entries.first.portions, {1: 1.5});
    expect(restored.entries.first.memberAdditions[1]!.single.grams, 30);
  });
}
