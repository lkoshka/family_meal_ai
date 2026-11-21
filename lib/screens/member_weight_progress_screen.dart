import 'package:family_meal_ai/localization/app_material.dart';

import '../database/app_database.dart';
import '../services/member_weight_progress.dart';
import '../services/profile_change_tracker.dart';
import '../theme/app_theme.dart';

class MemberWeightProgressScreen extends StatefulWidget {
  const MemberWeightProgressScreen({
    super.key,
    required this.memberId,
    required this.memberName,
  });

  final int memberId;
  final String memberName;

  @override
  State<MemberWeightProgressScreen> createState() =>
      _MemberWeightProgressScreenState();
}

class _MemberWeightProgressScreenState
    extends State<MemberWeightProgressScreen> {
  final AppDatabase _database = AppDatabase();
  final MemberWeightProgressStore _store = MemberWeightProgressStore();
  final ProfileChangeTracker _changes = ProfileChangeTracker();

  FamilyMember? _member;
  MemberWeightProgress _progress = const MemberWeightProgress();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final member = await _database.getFamilyMember(widget.memberId);
      if (member == null) {
        throw StateError('Участник семьи не найден');
      }
      final progress = await _store.load(
        memberId: member.id,
        currentWeightKg: member.weightKg,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _member = member;
        _progress = progress;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось загрузить прогресс: $error')),
      );
    }
  }

  Future<void> _addMeasurement() async {
    final controller = TextEditingController(
      text: _progress.latest?.weightKg.toStringAsFixed(1) ?? '',
    );
    var date = DateTime.now();
    String? errorText;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Theme(
        data: AppTheme.brandDark(dialogContext),
        child: StatefulBuilder(
          builder: (context, refresh) => AlertDialog(
            title: const Text('Новая запись веса'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: context.tr('Вес'),
                    suffixText: context.tr('кг'),
                    errorText: errorText == null
                        ? null
                        : context.tr(errorText!),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(_formatDate(date)),
                    onPressed: () async {
                      final selected = await showDatePicker(
                        context: dialogContext,
                        builder: (context, child) => Theme(
                          data: AppTheme.brandDark(context),
                          child: child!,
                        ),
                        initialDate: date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                        helpText: dialogContext.tr('Дата измерения'),
                        cancelText: dialogContext.tr('Отмена'),
                        confirmText: dialogContext.tr('Готово'),
                      );
                      if (selected != null) {
                        refresh(() => date = selected);
                      }
                    },
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () {
                  final weight = _parseWeight(controller.text);
                  if (weight == null) {
                    refresh(() => errorText = 'Введите корректный вес');
                    return;
                  }
                  Navigator.pop(dialogContext, true);
                },
                child: const Text('Сохранить'),
              ),
            ],
          ),
        ),
      ),
    );
    final weight = _parseWeight(controller.text);
    controller.dispose();
    if (confirmed != true || weight == null || _member == null) {
      return;
    }

    await _runSaving(() async {
      final updated = await _store.addMeasurement(
        memberId: widget.memberId,
        progress: _progress,
        date: date,
        weightKg: weight,
      );
      await _database.updateFamilyMember(
        id: _member!.id,
        name: _member!.name,
        weightKg: updated.latest!.weightKg,
      );
      await _changes.markChanged(
        familyId: _member!.familyId,
        memberId: _member!.id,
        kinds: const {ProfileChangeKind.nutrition},
      );
      final refreshed = await _database.getFamilyMember(_member!.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _progress = updated;
        _member = refreshed ?? _member;
      });
    });
  }

  Future<void> _setTarget() async {
    final controller = TextEditingController(
      text: _progress.targetWeightKg?.toStringAsFixed(1) ?? '',
    );
    String? errorText;
    final result = await showDialog<double?>(
      context: context,
      builder: (dialogContext) => Theme(
        data: AppTheme.brandDark(dialogContext),
        child: StatefulBuilder(
          builder: (context, refresh) => AlertDialog(
            title: const Text('Целевой вес'),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: context.tr('Целевой вес'),
                suffixText: context.tr('кг'),
                errorText: errorText == null ? null : context.tr(errorText!),
                border: const OutlineInputBorder(),
              ),
            ),
            actions: [
              if (_progress.targetWeightKg != null)
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, double.nan),
                  child: const Text('Убрать цель'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () {
                  final target = _parseWeight(controller.text);
                  if (target == null) {
                    refresh(() => errorText = 'Введите корректный вес');
                    return;
                  }
                  Navigator.pop(dialogContext, target);
                },
                child: const Text('Сохранить'),
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
    if (result == null) {
      return;
    }
    await _runSaving(() async {
      final updated = await _store.setTarget(
        memberId: widget.memberId,
        progress: _progress,
        targetWeightKg: result.isNaN ? null : result,
      );
      if (!mounted) {
        return;
      }
      setState(() => _progress = updated);
    });
  }

  Future<void> _removeMeasurement(WeightMeasurement measurement) async {
    if (_progress.measurements.length <= 1 || _member == null) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Theme(
        data: AppTheme.brandDark(dialogContext),
        child: AlertDialog(
          title: const Text('Удалить запись?'),
          content: Text(
            '${_formatDate(measurement.date)} · '
            '${measurement.weightKg.toStringAsFixed(1)} кг',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Удалить'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) {
      return;
    }
    await _runSaving(() async {
      final updated = await _store.removeMeasurement(
        memberId: widget.memberId,
        progress: _progress,
        date: measurement.date,
      );
      await _database.updateFamilyMember(
        id: _member!.id,
        name: _member!.name,
        weightKg: updated.latest!.weightKg,
      );
      await _changes.markChanged(
        familyId: _member!.familyId,
        memberId: _member!.id,
        kinds: const {ProfileChangeKind.nutrition},
      );
      final refreshed = await _database.getFamilyMember(_member!.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _progress = updated;
        _member = refreshed ?? _member;
      });
    });
  }

  Future<void> _runSaving(Future<void> Function() action) async {
    if (_saving) {
      return;
    }
    setState(() => _saving = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Не удалось сохранить: $error')));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  double? _parseWeight(String source) {
    final value = double.tryParse(source.trim().replaceAll(',', '.'));
    return value != null && value.isFinite && value >= 2 && value <= 300
        ? value
        : null;
  }

  String _formatDate(DateTime value) {
    final day = value.day.toString().padLeft(2, '0');
    final month = value.month.toString().padLeft(2, '0');
    return '$day.$month.${value.year}';
  }

  String _changeText() {
    final change = _progress.changeKg;
    if (change == null || change.abs() < 0.05) {
      return 'Пока без изменений';
    }
    final sign = change > 0 ? '+' : '−';
    return '$sign${change.abs().toStringAsFixed(1)} кг с первой записи';
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.brandDark(context),
      child: Scaffold(
        appBar: AppBar(title: Text('Вес: ${widget.memberName}')),
        body: BrandedPageBackground(
          child: SafeArea(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ResponsivePage(
                    child: BrandedScrollView(
                      builder: (context, controller) => ListView(
                        controller: controller,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  BrandColors.emeraldLight,
                                  BrandColors.emerald,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(28),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Прогресс веса',
                                  style: TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _Metric(
                                        label: 'Сейчас',
                                        value: _progress.latest == null
                                            ? '—'
                                            : '${_progress.latest!.weightKg.toStringAsFixed(1)} кг',
                                      ),
                                    ),
                                    Expanded(
                                      child: _Metric(
                                        label: 'Цель',
                                        value: _progress.targetWeightKg == null
                                            ? 'Не задана'
                                            : '${_progress.targetWeightKg!.toStringAsFixed(1)} кг',
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _changeText(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (_progress.targetProgress != null) ...[
                                  const SizedBox(height: 12),
                                  LinearProgressIndicator(
                                    value: _progress.targetProgress,
                                    minHeight: 9,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              FilledButton.icon(
                                onPressed: _saving ? null : _addMeasurement,
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Записать вес'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _saving ? null : _setTarget,
                                icon: const Icon(Icons.flag_outlined),
                                label: const Text('Изменить цель'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          if (_progress.measurements.isNotEmpty)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: SizedBox(
                                  height: 180,
                                  child: CustomPaint(
                                    painter: _WeightChartPainter(
                                      measurements: _progress.measurements,
                                      lineColor: BrandColors.champagne,
                                      gridColor: BrandColors.mutedOnDark
                                          .withValues(alpha: .28),
                                    ),
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 16),
                          const Text(
                            'История измерений',
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final measurement
                              in _progress.measurements.reversed)
                            Card(
                              child: ListTile(
                                leading: const Icon(
                                  Icons.monitor_weight_outlined,
                                ),
                                title: Text(
                                  '${measurement.weightKg.toStringAsFixed(1)} кг',
                                ),
                                subtitle: Text(_formatDate(measurement.date)),
                                trailing: _progress.measurements.length <= 1
                                    ? null
                                    : IconButton(
                                        tooltip: context.tr('Удалить'),
                                        onPressed: _saving
                                            ? null
                                            : () => _removeMeasurement(
                                                measurement,
                                              ),
                                        icon: const Icon(Icons.delete_outline),
                                      ),
                              ),
                            ),
                          const SizedBox(height: 20),
                          const Text(
                            'Новая запись обновляет текущий вес в профиле. '
                            'После этого приложение предложит пересчитать будущие порции меню.',
                            style: TextStyle(color: BrandColors.mutedOnDark),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: BrandColors.mutedOnDark)),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

class _WeightChartPainter extends CustomPainter {
  const _WeightChartPainter({
    required this.measurements,
    required this.lineColor,
    required this.gridColor,
  });

  final List<WeightMeasurement> measurements;
  final Color lineColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (measurements.isEmpty) {
      return;
    }
    var minimum = measurements.first.weightKg;
    var maximum = measurements.first.weightKg;
    for (final measurement in measurements.skip(1)) {
      if (measurement.weightKg < minimum) {
        minimum = measurement.weightKg;
      }
      if (measurement.weightKg > maximum) {
        maximum = measurement.weightKg;
      }
    }
    if ((maximum - minimum).abs() < 0.1) {
      minimum -= 1;
      maximum += 1;
    } else {
      minimum -= 0.5;
      maximum += 0.5;
    }
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var line = 0; line <= 3; line++) {
      final y = size.height * line / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final path = Path();
    final pointPaint = Paint()..color = lineColor;
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (var index = 0; index < measurements.length; index++) {
      final x = measurements.length == 1
          ? size.width / 2
          : size.width * index / (measurements.length - 1);
      final ratio =
          (measurements[index].weightKg - minimum) / (maximum - minimum);
      final y = size.height - (ratio * size.height);
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      canvas.drawCircle(Offset(x, y), 4.5, pointPaint);
    }
    if (measurements.length > 1) {
      canvas.drawPath(path, linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WeightChartPainter oldDelegate) =>
      oldDelegate.measurements != measurements ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.gridColor != gridColor;
}
