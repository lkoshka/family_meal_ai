import 'package:family_meal_ai/services/member_weight_progress.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('seeds history from the current profile weight', () async {
    final store = MemberWeightProgressStore();
    final progress = await store.load(memberId: 7, currentWeightKg: 72.4);

    expect(progress.measurements, hasLength(1));
    expect(progress.latest!.weightKg, 72.4);
  });

  test('same-day measurement replaces the previous value', () async {
    final store = MemberWeightProgressStore();
    var progress = const MemberWeightProgress();
    final date = DateTime(2026, 11, 15);
    progress = await store.addMeasurement(
      memberId: 7,
      progress: progress,
      date: date,
      weightKg: 71.8,
    );
    progress = await store.addMeasurement(
      memberId: 7,
      progress: progress,
      date: date,
      weightKg: 71.5,
    );

    expect(
      progress.measurements.where(
        (item) =>
            item.date.year == 2026 &&
            item.date.month == 11 &&
            item.date.day == 15,
      ),
      hasLength(1),
    );
    expect(progress.latest!.weightKg, 71.5);
  });

  test('profile weight change is added to the history', () async {
    final store = MemberWeightProgressStore();
    var progress = await store.load(memberId: 7, currentWeightKg: 72.4);
    expect(progress.measurements, hasLength(1));

    progress = await store.load(memberId: 7, currentWeightKg: 71.2);

    expect(progress.latest!.weightKg, 71.2);
  });

  test('target progress follows the direction of the goal', () {
    final progress = MemberWeightProgress(
      targetWeightKg: 65,
      measurements: [
        WeightMeasurement(date: DateTime(2026, 1, 1), weightKg: 75),
        WeightMeasurement(date: DateTime(2026, 2, 1), weightKg: 70),
      ],
    );

    expect(progress.changeKg, -5);
    expect(progress.targetProgress, 0.5);
  });
}
