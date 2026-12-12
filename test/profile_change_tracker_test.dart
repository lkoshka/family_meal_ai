import 'package:family_meal_ai/services/profile_change_tracker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('collects profile changes until a week is updated', () async {
    final tracker = ProfileChangeTracker();
    final monday = DateTime(2026, 11, 9);
    await tracker.markChanged(
      familyId: 3,
      memberId: 10,
      kinds: const {ProfileChangeKind.nutrition},
    );
    await tracker.markChanged(
      familyId: 3,
      memberId: 11,
      kinds: const {ProfileChangeKind.preferences},
    );

    final pending = await tracker.pendingForWeek(familyId: 3, monday: monday);
    expect(pending, isNotNull);
    expect(pending!.memberIds, {10, 11});
    expect(pending.kinds, {
      ProfileChangeKind.nutrition,
      ProfileChangeKind.preferences,
    });

    await tracker.markWeekApplied(
      familyId: 3,
      monday: monday,
      revision: pending.revision,
    );
    expect(await tracker.pendingForWeek(familyId: 3, monday: monday), isNull);
  });

  test('each saved week tracks its own applied revision', () async {
    final tracker = ProfileChangeTracker();
    final firstWeek = DateTime(2026, 11, 9);
    final nextWeek = DateTime(2026, 11, 16);
    await tracker.markChanged(
      familyId: 3,
      memberId: 10,
      kinds: const {ProfileChangeKind.nutrition},
    );
    final pending = (await tracker.pendingForWeek(
      familyId: 3,
      monday: firstWeek,
    ))!;
    await tracker.markWeekApplied(
      familyId: 3,
      monday: firstWeek,
      revision: pending.revision,
    );

    expect(
      await tracker.pendingForWeek(familyId: 3, monday: firstWeek),
      isNull,
    );
    expect(
      await tracker.pendingForWeek(familyId: 3, monday: nextWeek),
      isNotNull,
    );
  });
}
