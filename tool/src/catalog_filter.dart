import 'usda_models.dart';

class CatalogFilter {
  static const acceptedDataTypes = {'foundation_food', 'sr_legacy_food'};

  bool accepts(UsdaFood food, ValidationReport report) {
    if (!acceptedDataTypes.contains(food.dataType)) {
      report.rejectedDataType++;
      return false;
    }
    if (food.descriptionEn.isEmpty) {
      report.rejectedMissingDescription++;
      return false;
    }
    return true;
  }
}
