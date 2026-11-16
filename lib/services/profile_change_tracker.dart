import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

enum ProfileChangeKind { nutrition, preferences }

class PendingProfileChanges {
  const PendingProfileChanges({
    required this.revision,
    required this.kinds,
    required this.memberIds,
  });

  final int revision;
  final Set<ProfileChangeKind> kinds;
  final Set<int> memberIds;

  bool get affectsPreferences => kinds.contains(ProfileChangeKind.preferences);
}

class ProfileChangeTracker {
  static String _eventsKey(int familyId) =>
      'profile_change_events_v1_$familyId';

  static String _revisionKey(int familyId) =>
      'profile_change_revision_v1_$familyId';

  static String _weekKey(int familyId, DateTime monday) =>
      'profile_change_week_v1_${familyId}_${_dateKey(monday)}';

  Future<void> markChanged({
    required int familyId,
    required int memberId,
    required Set<ProfileChangeKind> kinds,
  }) async {
    if (kinds.isEmpty) {
      return;
    }
    final preferences = await SharedPreferences.getInstance();
    final revision = (preferences.getInt(_revisionKey(familyId)) ?? 0) + 1;
    final events = _readEvents(preferences, familyId)
      ..add({
        'revision': revision,
        'memberId': memberId,
        'kinds': kinds.map((kind) => kind.name).toList()..sort(),
      });
    if (events.length > 50) {
      events.removeRange(0, events.length - 50);
    }
    await preferences.setInt(_revisionKey(familyId), revision);
    if (!await preferences.setString(
      _eventsKey(familyId),
      jsonEncode(events),
    )) {
      throw StateError('Не удалось отметить изменение профиля');
    }
  }

  Future<PendingProfileChanges?> pendingForWeek({
    required int familyId,
    required DateTime monday,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final currentRevision = preferences.getInt(_revisionKey(familyId)) ?? 0;
    final appliedRevision = preferences.getInt(_weekKey(familyId, monday)) ?? 0;
    if (currentRevision <= appliedRevision) {
      return null;
    }

    final kinds = <ProfileChangeKind>{};
    final memberIds = <int>{};
    for (final event in _readEvents(preferences, familyId)) {
      final revision = event['revision'];
      if (revision is! int || revision <= appliedRevision) {
        continue;
      }
      final memberId = event['memberId'];
      if (memberId is int) {
        memberIds.add(memberId);
      }
      final rawKinds = event['kinds'];
      if (rawKinds is List) {
        for (final name in rawKinds) {
          for (final kind in ProfileChangeKind.values) {
            if (kind.name == name) {
              kinds.add(kind);
            }
          }
        }
      }
    }
    if (kinds.isEmpty) {
      kinds.addAll(ProfileChangeKind.values);
    }
    return PendingProfileChanges(
      revision: currentRevision,
      kinds: kinds,
      memberIds: memberIds,
    );
  }

  Future<void> markWeekApplied({
    required int familyId,
    required DateTime monday,
    required int revision,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.setInt(_weekKey(familyId, monday), revision)) {
      throw StateError('Не удалось сохранить версию меню');
    }
  }

  List<Map<String, dynamic>> _readEvents(
    SharedPreferences preferences,
    int familyId,
  ) {
    final source = preferences.getString(_eventsKey(familyId));
    if (source == null) {
      return [];
    }
    try {
      final decoded = jsonDecode(source);
      if (decoded is! List) {
        return [];
      }
      return [
        for (final value in decoded)
          if (value is Map) Map<String, dynamic>.from(value),
      ];
    } catch (_) {
      return [];
    }
  }
}

String _dateKey(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '${value.year}-$month-$day';
}
