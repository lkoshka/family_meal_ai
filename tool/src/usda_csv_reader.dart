import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:csv/csv_settings_autodetection.dart';

import 'usda_models.dart';

class UsdaCsvReader {
  static const _nutrientIds = {
    NutrientSelectorIds.protein,
    NutrientSelectorIds.fat,
    NutrientSelectorIds.carbs,
    NutrientSelectorIds.energy,
    NutrientSelectorIds.energyGeneral,
    NutrientSelectorIds.energySpecific,
  };

  Future<List<UsdaFood>> readFoods(Directory directory) async {
    final nutrientNames = await _readNutrientNames(directory);
    final nutrientsByFood = await _readNutrients(directory, nutrientNames);
    final categories = await _readCategories(directory);
    final foods = <UsdaFood>[];

    await for (final row in _readRows(directory, 'food.csv')) {
      final fdcId = _int(row.values['fdc_id']);
      if (fdcId == null) {
        throw _formatError('food.csv', row.lineNumber, 'missing fdc_id');
      }
      foods.add(
        UsdaFood(
          fdcId: fdcId,
          descriptionEn: _value(row.values['description']),
          dataType: _value(row.values['data_type']),
          usdaCategory: categories[_int(row.values['food_category_id'])],
          nutrients: nutrientsByFood[fdcId] ?? const {},
        ),
      );
    }

    return foods;
  }

  Future<Map<int, Map<int, double>>> _readNutrients(
    Directory directory,
    Map<int, String> nutrientNames,
  ) async {
    final nutrients = <int, Map<int, double>>{};

    await for (final row in _readRows(directory, 'food_nutrient.csv')) {
      final fdcId = _int(row.values['fdc_id']);
      final nutrientId = _int(row.values['nutrient_id']);
      if (fdcId == null ||
          nutrientId == null ||
          !_nutrientIds.contains(nutrientId) ||
          !nutrientNames.containsKey(nutrientId)) {
        continue;
      }
      final amount = _double(row.values['amount']);
      if (amount == null) {
        continue;
      }
      nutrients.putIfAbsent(fdcId, () => {})[nutrientId] = amount;
    }

    return nutrients;
  }

  Future<Map<int, String>> _readNutrientNames(Directory directory) async {
    final names = <int, String>{};
    await for (final row in _readRows(directory, 'nutrient.csv')) {
      final id = _int(row.values['id']);
      if (id != null) {
        names[id] = _value(row.values['name']);
      }
    }
    return names;
  }

  Future<Map<int, String>> _readCategories(Directory directory) async {
    final categories = <int, String>{};
    await for (final row in _readRows(directory, 'food_category.csv')) {
      final id = _int(row.values['id']);
      if (id != null) {
        categories[id] = _value(row.values['description']);
      }
    }
    return categories;
  }

  Stream<_CsvRow> _readRows(Directory directory, String filename) async* {
    final file = File('${directory.path}${Platform.pathSeparator}$filename');
    var lineNumber = 0;
    Map<int, String>? headers;

    try {
      final rows = file
          .openRead()
          .transform(utf8.decoder)
          .transform(
            CsvToListConverter(
              shouldParseNumbers: false,
              eol: null,
              csvSettingsDetector: FirstOccurrenceSettingsDetector(
                eols: const ['\r\n', '\n'],
              ),
            ),
          );

      await for (final values in rows) {
        lineNumber++;
        if (headers == null) {
          headers = {
            for (var index = 0; index < values.length; index++)
              index: _header(values[index], index),
          };
          if (headers.isEmpty) {
            throw _formatError(filename, lineNumber, 'empty header row');
          }
          continue;
        }

        final row = <String, String>{};
        for (var index = 0; index < headers.length; index++) {
          row[headers[index]!] = index < values.length
              ? _value(values[index])
              : '';
        }
        yield _CsvRow(row, lineNumber);
      }
    } on FormatException {
      rethrow;
    } catch (error) {
      throw _formatError(filename, lineNumber, error.toString());
    }
  }

  static String _header(Object? value, int index) {
    final text = _value(value);
    return index == 0 ? text.replaceFirst('\uFEFF', '') : text;
  }

  static String _value(Object? value) => value?.toString().trim() ?? '';

  static FormatException _formatError(
    String filename,
    int lineNumber,
    String message,
  ) {
    return FormatException('$filename line $lineNumber: $message');
  }

  static int? _int(String? value) => int.tryParse(value?.trim() ?? '');

  static double? _double(String? value) => double.tryParse(value?.trim() ?? '');
}

class NutrientSelectorIds {
  static const protein = 1003;
  static const fat = 1004;
  static const carbs = 1005;
  static const energy = 1008;
  static const energyGeneral = 2047;
  static const energySpecific = 2048;
}

class _CsvRow {
  const _CsvRow(this.values, this.lineNumber);

  final Map<String, String> values;
  final int lineNumber;
}
