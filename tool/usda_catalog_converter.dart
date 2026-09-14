import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as path;

import 'src/catalog_filter.dart';
import 'src/catalog_writer.dart';
import 'src/nutrient_selector.dart';
import 'src/usda_csv_reader.dart';
import 'src/usda_models.dart';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('foundation-dir', help: 'Foundation Foods CSV directory.')
    ..addOption('sr-legacy-dir', help: 'SR Legacy CSV directory.')
    ..addOption(
      'output-dir',
      defaultsTo: 'build/usda_catalog',
      help: 'Output directory. Defaults outside assets/data.',
    )
    ..addFlag('help', abbr: 'h', negatable: false);

  final options = parser.parse(arguments);
  if (options['help'] as bool ||
      options['foundation-dir'] == null ||
      options['sr-legacy-dir'] == null) {
    stdout.writeln(parser.usage);
    if (options['help'] as bool) {
      return;
    }
    exitCode = 64;
    return;
  }

  await UsdaCatalogConverter().convert(
    foundationDirectory: Directory(options['foundation-dir'] as String),
    srLegacyDirectory: Directory(options['sr-legacy-dir'] as String),
    outputDirectory: Directory(options['output-dir'] as String),
  );
}

class UsdaCatalogConverter {
  Future<void> convert({
    required Directory foundationDirectory,
    required Directory srLegacyDirectory,
    required Directory outputDirectory,
  }) async {
    _validateOutputDirectory(outputDirectory);
    final reader = UsdaCsvReader();
    final foods = [
      ...await reader.readFoods(foundationDirectory),
      ...await reader.readFoods(srLegacyDirectory),
    ];
    final report = ValidationReport()..foodsRead = foods.length;
    final filter = CatalogFilter();
    final selector = NutrientSelector();
    final convertedByFdcId = <int, ConvertedFood>{};
    final namesByNormalizedName = <String, List<int>>{};

    for (final food in foods) {
      if (!filter.accepts(food, report)) {
        continue;
      }
      final converted = selector.convert(food, report);
      if (converted == null) {
        continue;
      }

      final existing = convertedByFdcId[food.fdcId];
      if (existing != null) {
        report.duplicateFdcId++;
        if (_completeness(converted) > _completeness(existing)) {
          convertedByFdcId[food.fdcId] = converted;
        }
        continue;
      }
      convertedByFdcId[food.fdcId] = converted;
      final normalizedName = food.descriptionEn.trim().toLowerCase();
      namesByNormalizedName
          .putIfAbsent(normalizedName, () => [])
          .add(food.fdcId);
    }

    for (final entry in namesByNormalizedName.entries) {
      final ids = entry.value.toSet().toList()..sort();
      if (ids.length > 1) {
        report.duplicateNames++;
        report.duplicateNameRecords.add({
          'descriptionEn': entry.key,
          'fdcIds': ids,
        });
      }
    }
    report.accepted = convertedByFdcId.length;

    await CatalogWriter().write(
      outputDirectory: outputDirectory,
      foods: convertedByFdcId.values.toList(),
      report: report,
    );
  }

  void _validateOutputDirectory(Directory outputDirectory) {
    final requestedOutput = path.normalize(path.absolute(outputDirectory.path));
    final components = path
        .split(_comparablePath(requestedOutput))
        .where((component) => component.isNotEmpty)
        .toList();

    for (var index = 0; index + 1 < components.length; index++) {
      if (components[index] == 'assets' && components[index + 1] == 'data') {
        throw ArgumentError.value(
          outputDirectory.path,
          'outputDirectory',
          'must not contain assets/data path components',
        );
      }
    }
  }

  String _comparablePath(String value) {
    if (Platform.isWindows) {
      return value.toLowerCase();
    }
    return value;
  }
}

int _completeness(ConvertedFood food) {
  return [
    food.usdaCategory,
    food.descriptionEn,
    food.caloriesPer100g,
    food.proteinPer100g,
    food.fatPer100g,
    food.carbsPer100g,
  ].where((value) => value != null).length;
}
