import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/nutrient_selector.dart';
import '../../tool/src/usda_csv_reader.dart';
import '../../tool/usda_catalog_converter.dart';
import '../../tool/src/catalog_filter.dart';
import '../../tool/src/usda_models.dart';

void main() {
  final foundation = Directory('test/tool/fixtures/foundation');
  final srLegacy = Directory('test/tool/fixtures/sr_legacy');

  test('accepts only USDA machine data types', () {
    final filter = CatalogFilter();
    final accepted = ValidationReport();
    final rejected = ValidationReport();

    for (final dataType in ['foundation_food', 'sr_legacy_food']) {
      expect(filter.accepts(_foodWithDataType(dataType), accepted), isTrue);
    }
    for (final dataType in [
      'Foundation',
      'SR Legacy',
      'Foundation Foods',
      'Branded',
      'branded_food',
      'FNDDS',
      'survey_fndds_food',
      'other',
    ]) {
      expect(filter.accepts(_foodWithDataType(dataType), rejected), isFalse);
    }

    expect(accepted.rejectedDataType, 0);
    expect(rejected.rejectedDataType, 8);
  });

  test(
    'keeps missing energy, nutrients, and description counters separate',
    () {
      final selector = NutrientSelector();
      final energyMissing = ValidationReport();
      final proteinMissing = ValidationReport();
      final descriptionMissing = ValidationReport();

      expect(
        selector.convert(
          _foodWithNutrients({1003: 1, 1004: 2, 1005: 3}),
          energyMissing,
        ),
        isNull,
      );
      expect(
        selector.convert(
          _foodWithNutrients({1004: 2, 1005: 3, 1008: 10}),
          proteinMissing,
        ),
        isNull,
      );
      expect(
        CatalogFilter().accepts(
          _foodWithNutrients({1003: 1, 1004: 2, 1005: 3, 1008: 10}, ''),
          descriptionMissing,
        ),
        isFalse,
      );

      expect(energyMissing.energyMissing, 1);
      expect(energyMissing.rejectedMissingNutrients, 0);
      expect(proteinMissing.energyMissing, 0);
      expect(proteinMissing.rejectedMissingNutrients, 1);
      expect(descriptionMissing.rejectedMissingDescription, 1);
      expect(descriptionMissing.rejectedMissingNutrients, 0);
    },
  );

  test(
    'reads BOM, CRLF, quoted commas, and quoted newlines as a stream',
    () async {
      final input = await Directory.systemTemp.createTemp('usda_csv_test_');
      addTearDown(() => input.delete(recursive: true));
      await File('${input.path}${Platform.pathSeparator}food.csv')
          .writeAsString(
            '\uFEFFfdc_id,description,data_type,food_category_id\r\n'
            '1,"Name,\nwith newline",foundation_food,1\r\n',
          );
      await File('${input.path}${Platform.pathSeparator}food_nutrient.csv')
          .writeAsString(
            'fdc_id,nutrient_id,amount\r\n'
            '1,1003,1\r\n1,1004,2\r\n1,1005,3\r\n1,1008,4\r\n',
          );
      await File(
        '${input.path}${Platform.pathSeparator}nutrient.csv',
      ).writeAsString(
        'id,name\r\n1003,Protein\r\n1004,Fat\r\n1005,Carbs\r\n1008,Energy\r\n',
      );
      await File('${input.path}${Platform.pathSeparator}food_category.csv')
          .writeAsString('id,description\r\n1,Produce\r\n');

      final foods = await UsdaCsvReader().readFoods(input);

      expect(foods.single.descriptionEn, 'Name,\nwith newline');
      expect(foods.single.nutrients, {1003: 1, 1004: 2, 1005: 3, 1008: 4});
    },
  );

  test(
    'rejects relative production asset output before reading CSVs',
    () async {
      final productionJson = await File('assets/data/food_products.json')
          .readAsBytes();
      final productionManifest = await File(
        'assets/data/food_catalog_manifest.json',
      ).readAsBytes();
      final paths = [
        'assets/data',
        'assets/data/generated',
        'assets/data/../data',
      ];
      if (Platform.isWindows) {
        paths.add('ASSETS/DATA');
      }

      for (final outputPath in paths) {
        expect(
          () => UsdaCatalogConverter().convert(
            foundationDirectory: Directory('missing-foundation'),
            srLegacyDirectory: Directory('missing-sr-legacy'),
            outputDirectory: Directory(outputPath),
          ),
          throwsA(isA<ArgumentError>()),
        );
      }

      expect(
        await File('assets/data/food_products.json').readAsBytes(),
        productionJson,
      );
      expect(
        await File('assets/data/food_catalog_manifest.json').readAsBytes(),
        productionManifest,
      );
      expect(
        File('assets/data/generated/food_products_en.json').existsSync(),
        isFalse,
      );
    },
  );

  test(
    'rejects absolute production asset output before reading CSVs',
    () async {
      final productionJson = await File('assets/data/food_products.json')
          .readAsBytes();
      final productionManifest = await File(
        'assets/data/food_catalog_manifest.json',
      ).readAsBytes();
      final output = Directory('assets/data').absolute;

      expect(
        () => UsdaCatalogConverter().convert(
          foundationDirectory: Directory('missing-foundation'),
          srLegacyDirectory: Directory('missing-sr-legacy'),
          outputDirectory: output,
        ),
        throwsA(isA<ArgumentError>()),
      );

      expect(
        await File('assets/data/food_products.json').readAsBytes(),
        productionJson,
      );
      expect(
        await File('assets/data/food_catalog_manifest.json').readAsBytes(),
        productionManifest,
      );
      expect(
        File('assets/data/generated/food_products_en.json').existsSync(),
        isFalse,
      );
    },
  );

  test(
    'converts fixtures with nutrient joins, filters, reports, and stable order',
    () async {
      final output = await Directory.systemTemp.createTemp(
        'usda_catalog_test_',
      );
      addTearDown(() => output.delete(recursive: true));

      await UsdaCatalogConverter().convert(
        foundationDirectory: foundation,
        srLegacyDirectory: srLegacy,
        outputDirectory: output,
      );

      final foods = jsonDecode(
        await File(
          '${output.path}${Platform.pathSeparator}food_products_en.json',
        ).readAsString(),
      ) as List<dynamic>;
      final report = jsonDecode(
        await File(
          '${output.path}${Platform.pathSeparator}validation_report.json',
        ).readAsString(),
      ) as Map<String, dynamic>;

      expect(foods.map((food) => food['fdcId']), [1, 3, 6, 7, 8]);
      expect(foods[0]['descriptionEn'], 'Apple, raw');
      expect(foods[0]['energyNutrientId'], 2048);
      expect(
        foods.firstWhere((food) => food['fdcId'] == 8)['energyNutrientId'],
        2047,
      );
      expect(
        foods.firstWhere((food) => food['fdcId'] == 3)['energyNutrientId'],
        1008,
      );
      expect(report['rejectedDataType'], 2);
      expect(report['energyMissing'], 1);
      expect(report['rejectedNegativeValue'], 1);
      expect(report['duplicateFdcId'], 1);
      expect(report['duplicateNames'], 1);
      expect(report['energyDecisions'], hasLength(1));
      expect(report['energyDecisions'][0]['selected']['nutrientId'], 2048);
    },
  );

  test('does not read or write production assets', () async {
    final output = await Directory.systemTemp.createTemp('usda_catalog_test_');
    addTearDown(() => output.delete(recursive: true));

    await UsdaCatalogConverter().convert(
      foundationDirectory: foundation,
      srLegacyDirectory: srLegacy,
      outputDirectory: output,
    );

    expect(File('assets/data/food_products.json').existsSync(), isTrue);
    expect(File('assets/data/food_catalog_manifest.json').existsSync(), isTrue);
    expect(
      File('${output.path}${Platform.pathSeparator}food_products_en.json')
          .existsSync(),
      isTrue,
    );
  });
}

UsdaFood _foodWithDataType(String dataType) => UsdaFood(
  fdcId: 1,
  descriptionEn: 'Test food',
  dataType: dataType,
  usdaCategory: 'Produce',
  nutrients: const {},
);

UsdaFood _foodWithNutrients(
  Map<int, double> nutrients, [
  String descriptionEn = 'Test food',
]) => UsdaFood(
  fdcId: 1,
  descriptionEn: descriptionEn,
  dataType: 'foundation_food',
  usdaCategory: 'Produce',
  nutrients: nutrients,
);
