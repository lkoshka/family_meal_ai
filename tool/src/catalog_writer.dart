import 'dart:convert';
import 'dart:io';

import 'usda_models.dart';

class CatalogWriter {
  Future<void> write({
    required Directory outputDirectory,
    required List<ConvertedFood> foods,
    required ValidationReport report,
  }) async {
    await outputDirectory.create(recursive: true);
    final sorted = [...foods]
      ..sort((left, right) => left.fdcId.compareTo(right.fdcId));
    final json = const JsonEncoder.withIndent('  ')
        .convert([for (final food in sorted) food.toJson()]);
    await File(
      '${outputDirectory.path}${Platform.pathSeparator}food_products_en.json',
    ).writeAsString('$json\n');
    await File(
      '${outputDirectory.path}${Platform.pathSeparator}validation_report.json',
    ).writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(report.toJson())}\n',
    );
  }
}
