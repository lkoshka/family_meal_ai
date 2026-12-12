import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:family_meal_ai/database/app_database.dart';
import 'package:family_meal_ai/services/food_product_seeder.dart';

void main() {
  late AppDatabase database;
  late _MemoryAssetBundle bundle;

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    bundle = _MemoryAssetBundle(
      manifest: _manifest('v1'),
      products: jsonEncode([_product()]),
    );
  });

  tearDown(() async {
    await database.close();
  });

  test('imports catalog and saves metadata after the first import', () async {
    await FoodProductSeeder.seedIfNeeded(database, bundle: bundle);

    expect((await database.getAllFoodProducts()).length, 1);
    expect((await database.getLatestCatalogMetadata())?.catalogVersion, 'v1');
    expect(
      bundle.loadedKeys,
      contains('assets/data/food_catalog_manifest.json'),
    );
    expect(bundle.loadedKeys, contains('assets/data/food_products.json'));
  });

  test(
    'skips the large catalog when the manifest is already imported',
    () async {
      await FoodProductSeeder.seedIfNeeded(database, bundle: bundle);
      bundle.manifest = jsonEncode(_manifest('v1'));
      bundle.throwOnProductsLoad = true;

      await FoodProductSeeder.seedIfNeeded(database, bundle: bundle);

      expect((await database.getAllFoodProducts()).length, 1);
      expect(bundle.productLoadCount, 1);
    },
  );

  test('imports again when the manifest version changes', () async {
    await FoodProductSeeder.seedIfNeeded(database, bundle: bundle);
    bundle.manifest = jsonEncode(_manifest('v2'));

    await FoodProductSeeder.seedIfNeeded(database, bundle: bundle);

    expect((await database.getAllFoodProducts()).length, 1);
    expect((await database.getLatestCatalogMetadata())?.catalogVersion, 'v2');
    expect(bundle.productLoadCount, 2);
  });

  test('rolls back products and metadata when import fails', () async {
    bundle.products = jsonEncode([
      _product(),
      <String, dynamic>{'name': 'Broken'},
    ]);

    expect(
      () => FoodProductSeeder.seedIfNeeded(database, bundle: bundle),
      throwsA(isA<TypeError>()),
    );

    expect(await database.getAllFoodProducts(), isEmpty);
    expect(await database.getLatestCatalogMetadata(), isNull);
  });

  test('imports a second catalog without reloading the local catalog', () async {
    await FoodProductSeeder.seedIfNeeded(database, bundle: bundle);
    await database.addFoodProduct(
      name: 'Свои яблоки',
      state: 'raw',
      category: 'custom',
      source: 'user',
      caloriesPer100g: 17,
      proteinPer100g: 1,
      fatPer100g: 0,
      carbsPer100g: 3,
    );
    bundle.manifest = jsonEncode(_manifest('usda-v1', source: 'usda_offline'));
    bundle.products = jsonEncode([
      {..._product(), 'name': 'Свои яблоки', 'source': 'usda_sr_legacy'},
      {..._product(), 'name': 'Яблоко сырое', 'nameEn': 'Apple raw', 'source': 'usda_sr_legacy', 'sourceId': '3'},
    ]);
    await FoodProductSeeder.seedIfNeeded(database, bundle: bundle);

    expect((await database.getAllFoodProducts()).length, 3);
    expect((await database.getFoodProductByExactName('Свои яблоки'))?.source, 'user');
    expect((await database.searchFoodProducts('ябло')).length, 2);
    expect((await database.searchFoodProducts('apple')).single.name, 'Яблоко сырое');

    bundle.manifest = jsonEncode(_manifest('v1'));
    bundle.throwOnProductsLoad = true;
    await FoodProductSeeder.seedIfNeeded(database, bundle: bundle);
    expect((await database.getAllFoodProducts()).length, 3);
  });

  test('keeps records with distinct source IDs separate', () async {
    bundle.products = jsonEncode([
      _product(),
      {..._product(), 'name': 'Тестовый продукт (USDA 2)', 'sourceId': '2'},
    ]);
    await FoodProductSeeder.seedIfNeeded(database, bundle: bundle);
    expect((await database.getAllFoodProducts()).length, 2);
    expect((await database.searchFoodProducts('тестовый')).length, 2);
  });
}

Map<String, dynamic> _manifest(String version, {String source = 'test'}) => {
  'catalogVersion': version,
  'source': source,
  'sourceHash': 'hash-$version',
};

Map<String, dynamic> _product() => {
  'name': 'Тестовый продукт',
  'nameEn': 'Test product',
  'aliases': [
    {'name': 'тест', 'locale': 'ru'},
  ],
  'state': 'raw',
  'caloriesPer100g': 100,
  'proteinPer100g': 10,
  'fatPer100g': 2,
  'carbsPer100g': 5,
  'gramsPerMl': null,
  'category': 'test',
  'source': 'test',
  'sourceId': '1',
};

class _MemoryAssetBundle extends CachingAssetBundle {
  _MemoryAssetBundle({
    required Map<String, dynamic> manifest,
    required this.products,
  }) : manifest = jsonEncode(manifest);

  String manifest;
  String products;
  bool throwOnProductsLoad = false;
  int productLoadCount = 0;
  final List<String> loadedKeys = [];

  @override
  Future<ByteData> load(String key) async {
    loadedKeys.add(key);

    if (key == 'assets/data/food_catalog_manifest.json') {
      return _bytes(manifest);
    }

    if (key == 'assets/data/food_products.json') {
      productLoadCount++;
      if (throwOnProductsLoad) {
        throw StateError('food_products.json should not be loaded');
      }
      return _bytes(products);
    }

    throw StateError('Unexpected asset: $key');
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    loadedKeys.add(key);

    if (key == 'assets/data/food_catalog_manifest.json') {
      return manifest;
    }

    if (key == 'assets/data/food_products.json') {
      productLoadCount++;
      if (throwOnProductsLoad) {
        throw StateError('food_products.json should not be loaded');
      }
      return products;
    }

    throw StateError('Unexpected asset: $key');
  }

  ByteData _bytes(String value) {
    return ByteData.view(Uint8List.fromList(utf8.encode(value)).buffer);
  }
}
