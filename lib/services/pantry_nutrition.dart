/// Returns a weight only for units that represent an unambiguous mass.
double? pantryWeightGrams(String amount, String unit) {
  if (unit != 'г' && unit != 'кг') return null;
  final value = double.tryParse(amount.trim().replaceAll(',', '.'));
  if (value == null || !value.isFinite || value <= 0) return null;
  final grams = unit == 'кг' ? value * 1000 : value;
  return grams.isFinite ? grams : null;
}

String pantryNutritionLabel({
  required String amount,
  required String unit,
  required double caloriesPer100g,
  required double proteinPer100g,
  required double fatPer100g,
  required double carbsPer100g,
  double? savedWeightGrams,
}) {
  final measured = savedWeightGrams ?? pantryWeightGrams(amount, unit);
  final weight = measured != null && measured.isFinite && measured > 0
      ? measured
      : null;
  final ratio = weight == null ? 1.0 : weight / 100;
  final label = weight == null
      ? 'На 100 г'
      : 'Для ${weight.toStringAsFixed(weight == weight.roundToDouble() ? 0 : 1)} г';
  return '$label: ${(caloriesPer100g * ratio).toStringAsFixed(0)} ккал · '
      'Б ${(proteinPer100g * ratio).toStringAsFixed(1)} · '
      'Ж ${(fatPer100g * ratio).toStringAsFixed(1)} · '
      'У ${(carbsPer100g * ratio).toStringAsFixed(1)} г';
}
