class IngredientDisplayQuantity {
  const IngredientDisplayQuantity({required this.amount, required this.unit});

  final double amount;
  final String unit;

  String get text {
    final rounded = amount.roundToDouble();
    final value = (amount - rounded).abs() < 0.05
        ? rounded.toStringAsFixed(0)
        : amount.toStringAsFixed(1);
    return '$value $unit';
  }
}

class IngredientQuantityFormatter {
  static IngredientDisplayQuantity format({
    required String name,
    required double amount,
    required String unit,
    required double multiplier,
    double? weightGrams,
    bool forCooking = false,
  }) {
    final normalizedUnit = unit.trim().toLowerCase();
    final scaledAmount = amount * multiplier;
    if (normalizedUnit == 'шт' || normalizedUnit == 'шт.') {
      return IngredientDisplayQuantity(
        amount: _wholeItems(scaledAmount, forCooking: forCooking),
        unit: 'шт.',
      );
    }
    if (normalizedUnit == 'мл') {
      return IngredientDisplayQuantity(amount: scaledAmount, unit: 'мл');
    }

    final grams = (weightGrams ?? _grams(amount, normalizedUnit)) * multiplier;
    final normalizedName = name.trim().toLowerCase();
    if (RegExp(r'(^|\s)яйц').hasMatch(normalizedName)) {
      final pieces = grams / 50;
      return IngredientDisplayQuantity(
        amount: _wholeItems(pieces, forCooking: forCooking),
        unit: 'шт.',
      );
    }
    if (_isLiquid(normalizedName)) {
      return IngredientDisplayQuantity(
        amount: grams / _density(normalizedName),
        unit: 'мл',
      );
    }
    return IngredientDisplayQuantity(amount: grams, unit: 'г');
  }

  static double _grams(double amount, String unit) => switch (unit) {
    'кг' => amount * 1000,
    _ => amount,
  };

  static double _wholeItems(double value, {required bool forCooking}) =>
      forCooking
      ? value.ceilToDouble()
      : value.roundToDouble().clamp(1, double.infinity).toDouble();

  static bool _isLiquid(String name) {
    // The phrase describes the packing medium, not the product itself.
    // Canned tuna and similar solid foods must remain measured by weight.
    if (name.contains('в собственном соку')) {
      return false;
    }
    // «Сливочное масло» содержит корень «сливк», но должно
    // оставаться в граммах, а не превращаться в миллилитры как сливки.
    if (RegExp(r'сливочн.*масл').hasMatch(name)) {
      return false;
    }
    return RegExp(
      r'вода|молок|сливк|кефир|бульон|сок|уксус|соус|'
      r'оливков.*масл|растительн.*масл|подсолнечн.*масл|кунжутн.*масл',
    ).hasMatch(name);
  }

  static double _density(String name) {
    if (RegExp(r'оливков.*масл|растительн.*масл|подсолнечн.*масл|кунжутн.*масл')
        .hasMatch(name)) {
      return 0.92;
    }
    if (RegExp(r'молок|сливк|кефир').hasMatch(name)) {
      return 1.03;
    }
    return 1;
  }
}
