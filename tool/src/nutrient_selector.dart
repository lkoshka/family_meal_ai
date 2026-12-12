import 'usda_models.dart';

class NutrientSelector {
  static const proteinId = 1003;
  static const fatId = 1004;
  static const carbsId = 1005;
  static const energySpecificId = 2048;
  static const energyGeneralId = 2047;
  static const energyId = 1008;

  EnergyDecision selectEnergy(UsdaFood food) {
    const priority = [energySpecificId, energyGeneralId, energyId];
    final available = [
      for (final id in priority)
        if (food.nutrients.containsKey(id))
          {'nutrientId': id, 'value': food.nutrients[id]},
    ];
    if (available.isEmpty) {
      return const EnergyDecision(
        selectedNutrientId: null,
        selectedValue: null,
        rejectedValues: [],
      );
    }

    final selected = available.first;
    return EnergyDecision(
      selectedNutrientId: selected['nutrientId'] as int,
      selectedValue: selected['value'] as double,
      rejectedValues: available.skip(1).toList(),
    );
  }

  ConvertedFood? convert(UsdaFood food, ValidationReport report) {
    final energy = selectEnergy(food);
    if (energy.selectedValue == null) {
      report.energyMissing++;
      return null;
    }
    final protein = food.nutrients[proteinId];
    final fat = food.nutrients[fatId];
    final carbs = food.nutrients[carbsId];
    if (protein == null || fat == null || carbs == null) {
      report.rejectedMissingNutrients++;
      return null;
    }
    if ([
      energy.selectedValue!,
      protein,
      fat,
      carbs,
    ].any((value) => value < 0)) {
      report.rejectedNegativeValue++;
      return null;
    }

    if (energy.rejectedValues.isNotEmpty) {
      report.energyDecisions.add({
        'fdcId': food.fdcId,
        'selected': {
          'nutrientId': energy.selectedNutrientId,
          'value': energy.selectedValue,
        },
        'rejected': energy.rejectedValues,
      });
    }

    return ConvertedFood(
      fdcId: food.fdcId,
      descriptionEn: food.descriptionEn,
      dataType: food.dataType,
      usdaCategory: food.usdaCategory,
      caloriesPer100g: energy.selectedValue!,
      proteinPer100g: protein,
      fatPer100g: fat,
      carbsPer100g: carbs,
      energyNutrientId: energy.selectedNutrientId!,
    );
  }
}
