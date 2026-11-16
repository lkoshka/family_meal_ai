import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class WeightMeasurement {
  const WeightMeasurement({required this.date, required this.weightKg});

  final DateTime date;
  final double weightKg;

  Map<String, Object> toJson() => {
    'date': _dateKey(date),
    'weightKg': weightKg,
  };

  factory WeightMeasurement.fromJson(Map<String, dynamic> value) {
    final date = DateTime.tryParse('${value['date']}');
    final weight = value['weightKg'];
    if (date == null || weight is! num || !weight.isFinite || weight <= 0) {
      throw const FormatException('Invalid weight measurement');
    }
    return WeightMeasurement(
      date: DateTime(date.year, date.month, date.day),
      weightKg: weight.toDouble(),
    );
  }
}

class MemberWeightProgress {
  const MemberWeightProgress({
    this.targetWeightKg,
    this.measurements = const [],
  });

  final double? targetWeightKg;
  final List<WeightMeasurement> measurements;

  WeightMeasurement? get first =>
      measurements.isEmpty ? null : measurements.first;

  WeightMeasurement? get latest =>
      measurements.isEmpty ? null : measurements.last;

  double? get changeKg {
    if (first == null || latest == null) {
      return null;
    }
    return latest!.weightKg - first!.weightKg;
  }

  double? get targetProgress {
    final start = first?.weightKg;
    final current = latest?.weightKg;
    final target = targetWeightKg;
    if (start == null || current == null || target == null || start == target) {
      return null;
    }
    final progress = (current - start) / (target - start);
    return progress.clamp(0.0, 1.0).toDouble();
  }

  MemberWeightProgress copyWith({
    double? targetWeightKg,
    bool clearTarget = false,
    List<WeightMeasurement>? measurements,
  }) {
    return MemberWeightProgress(
      targetWeightKg: clearTarget
          ? null
          : targetWeightKg ?? this.targetWeightKg,
      measurements: measurements ?? this.measurements,
    );
  }

  Map<String, Object?> toJson() => {
    'targetWeightKg': targetWeightKg,
    'measurements': measurements.map((item) => item.toJson()).toList(),
  };
}

class MemberWeightProgressStore {
  static String _key(int memberId) => 'member_weight_progress_v1_$memberId';

  Future<MemberWeightProgress> load({
    required int memberId,
    double? currentWeightKg,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_key(memberId));
    MemberWeightProgress progress;
    if (saved == null) {
      progress = const MemberWeightProgress();
    } else {
      progress = _decode(saved);
    }

    if (currentWeightKg != null &&
        currentWeightKg.isFinite &&
        currentWeightKg > 0 &&
        (progress.latest == null ||
            (progress.latest!.weightKg - currentWeightKg).abs() >= 0.01)) {
      progress = await addMeasurement(
        memberId: memberId,
        progress: progress,
        date: DateTime.now(),
        weightKg: currentWeightKg,
      );
    }
    return progress;
  }

  Future<MemberWeightProgress> addMeasurement({
    required int memberId,
    required MemberWeightProgress progress,
    required DateTime date,
    required double weightKg,
  }) async {
    if (!weightKg.isFinite || weightKg < 2 || weightKg > 300) {
      throw ArgumentError.value(weightKg, 'weightKg');
    }
    final normalizedDate = DateTime(date.year, date.month, date.day);
    final updated = [
      for (final item in progress.measurements)
        if (!_sameDay(item.date, normalizedDate)) item,
      WeightMeasurement(date: normalizedDate, weightKg: weightKg),
    ]..sort((left, right) => left.date.compareTo(right.date));
    final result = progress.copyWith(measurements: updated);
    await save(memberId: memberId, progress: result);
    return result;
  }

  Future<MemberWeightProgress> removeMeasurement({
    required int memberId,
    required MemberWeightProgress progress,
    required DateTime date,
  }) async {
    final updated = progress.measurements
        .where((item) => !_sameDay(item.date, date))
        .toList();
    final result = progress.copyWith(measurements: updated);
    await save(memberId: memberId, progress: result);
    return result;
  }

  Future<MemberWeightProgress> setTarget({
    required int memberId,
    required MemberWeightProgress progress,
    double? targetWeightKg,
  }) async {
    if (targetWeightKg != null &&
        (!targetWeightKg.isFinite ||
            targetWeightKg < 2 ||
            targetWeightKg > 300)) {
      throw ArgumentError.value(targetWeightKg, 'targetWeightKg');
    }
    final result = targetWeightKg == null
        ? progress.copyWith(clearTarget: true)
        : progress.copyWith(targetWeightKg: targetWeightKg);
    await save(memberId: memberId, progress: result);
    return result;
  }

  Future<void> save({
    required int memberId,
    required MemberWeightProgress progress,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      _key(memberId),
      jsonEncode(progress.toJson()),
    );
    if (!saved) {
      throw StateError('Не удалось сохранить историю веса');
    }
  }

  MemberWeightProgress _decode(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map) {
        throw const FormatException();
      }
      final target = decoded['targetWeightKg'];
      final rawMeasurements = decoded['measurements'];
      final measurements = <WeightMeasurement>[];
      if (rawMeasurements is List) {
        for (final value in rawMeasurements) {
          if (value is Map) {
            try {
              measurements.add(
                WeightMeasurement.fromJson(Map<String, dynamic>.from(value)),
              );
            } catch (_) {
              // One damaged record must not hide the rest of the history.
            }
          }
        }
      }
      measurements.sort((left, right) => left.date.compareTo(right.date));
      return MemberWeightProgress(
        targetWeightKg: target is num && target.isFinite
            ? target.toDouble()
            : null,
        measurements: measurements,
      );
    } catch (_) {
      return const MemberWeightProgress();
    }
  }

  static bool _sameDay(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}

String _dateKey(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '${value.year}-$month-$day';
}
