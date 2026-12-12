class UsdaFood {
  const UsdaFood({
    required this.fdcId,
    required this.descriptionEn,
    required this.dataType,
    required this.usdaCategory,
    required this.nutrients,
  });

  final int fdcId;
  final String descriptionEn;
  final String dataType;
  final String? usdaCategory;
  final Map<int, double> nutrients;
}

class ConvertedFood {
  const ConvertedFood({
    required this.fdcId,
    required this.descriptionEn,
    required this.dataType,
    required this.usdaCategory,
    required this.caloriesPer100g,
    required this.proteinPer100g,
    required this.fatPer100g,
    required this.carbsPer100g,
    required this.energyNutrientId,
  });

  final int fdcId;
  final String descriptionEn;
  final String dataType;
  final String? usdaCategory;
  final double caloriesPer100g;
  final double proteinPer100g;
  final double fatPer100g;
  final double carbsPer100g;
  final int energyNutrientId;

  Map<String, dynamic> toJson() => {
    'fdcId': fdcId,
    'descriptionEn': descriptionEn,
    'dataType': dataType,
    'usdaCategory': usdaCategory,
    'caloriesPer100g': caloriesPer100g,
    'proteinPer100g': proteinPer100g,
    'fatPer100g': fatPer100g,
    'carbsPer100g': carbsPer100g,
    'energyNutrientId': energyNutrientId,
  };
}

class EnergyDecision {
  const EnergyDecision({
    required this.selectedNutrientId,
    required this.selectedValue,
    required this.rejectedValues,
  });

  final int? selectedNutrientId;
  final double? selectedValue;
  final List<Map<String, dynamic>> rejectedValues;
}

class ValidationReport {
  int foodsRead = 0;
  int accepted = 0;
  int rejectedDataType = 0;
  int rejectedMissingNutrients = 0;
  int rejectedNegativeValue = 0;
  int duplicateFdcId = 0;
  int duplicateNames = 0;
  int energyMissing = 0;
  int rejectedMissingDescription = 0;
  final List<Map<String, dynamic>> energyDecisions = [];
  final List<Map<String, dynamic>> duplicateNameRecords = [];

  Map<String, dynamic> toJson() => {
    'foodsRead': foodsRead,
    'accepted': accepted,
    'rejectedDataType': rejectedDataType,
    'rejectedMissingNutrients': rejectedMissingNutrients,
    'rejectedNegativeValue': rejectedNegativeValue,
    'duplicateFdcId': duplicateFdcId,
    'duplicateNames': duplicateNames,
    'energyMissing': energyMissing,
    'rejectedMissingDescription': rejectedMissingDescription,
    'energyDecisions': energyDecisions,
    'duplicateNameRecords': duplicateNameRecords,
  };
}
