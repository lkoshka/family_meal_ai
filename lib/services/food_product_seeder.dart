import 'dart:convert';

import 'package:flutter/services.dart';

import '../database/app_database.dart';

class FoodProductSeeder {
  static Future<void> seedIfNeeded(
    AppDatabase database, {
    AssetBundle? bundle,
  }) async {
    final assets = bundle ?? rootBundle;
    final manifestString = await assets.loadString(
      'assets/data/food_catalog_manifest.json',
    );
    final manifest = jsonDecode(manifestString) as Map<String, dynamic>;
    final catalogVersion = manifest['catalogVersion'] as String;
    final source = manifest['source'] as String;
    final sourceHash = manifest['sourceHash'] as String;

    if (await database.isCatalogMetadataMatching(
      catalogVersion: catalogVersion,
      source: source,
      sourceHash: sourceHash,
    )) {
      return;
    }

    final jsonString = await assets.loadString(
      'assets/data/food_products.json',
    );
    final List<dynamic> products = jsonDecode(jsonString);

    await database.transaction(() async {
      for (final item in products) {
        final product = item as Map<String, dynamic>;
        final name = product['name'] as String;
        final nameEn = product['nameEn'] as String?;

        final existing = await database.getFoodProductByName(name);

        late final int foodProductId;

        if (existing != null) {
          foodProductId = existing.id;

          await database.updateFoodProduct(
            id: existing.id,
            state: product['state'] as String,
            category: product['category'] as String,
            source: product['source'] as String,
            sourceId: product['sourceId'] as String?,
            nameEn: nameEn,
            caloriesPer100g: (product['caloriesPer100g'] as num).toDouble(),
            proteinPer100g: (product['proteinPer100g'] as num).toDouble(),
            fatPer100g: (product['fatPer100g'] as num).toDouble(),
            carbsPer100g: (product['carbsPer100g'] as num).toDouble(),
            gramsPerMl: (product['gramsPerMl'] as num?)?.toDouble(),
          );
        } else {
          foodProductId = await database.addFoodProduct(
            name: name,
            nameEn: nameEn,
            state: product['state'] as String,
            category: product['category'] as String,
            source: product['source'] as String,
            sourceId: product['sourceId'] as String?,
            caloriesPer100g: (product['caloriesPer100g'] as num).toDouble(),
            proteinPer100g: (product['proteinPer100g'] as num).toDouble(),
            fatPer100g: (product['fatPer100g'] as num).toDouble(),
            carbsPer100g: (product['carbsPer100g'] as num).toDouble(),
            gramsPerMl: (product['gramsPerMl'] as num?)?.toDouble(),
          );
        }

        final aliases = product['aliases'] as List<dynamic>? ?? const [];
        for (final item in aliases) {
          final alias = item as Map<String, dynamic>;
          await database.addFoodProductAlias(
            foodProductId: foodProductId,
            alias: alias['name'] as String,
            locale: alias['locale'] as String? ?? 'ru',
          );
        }
      }

      await database.saveCatalogMetadata(
        catalogVersion: catalogVersion,
        source: source,
        sourceHash: sourceHash,
      );
    });
  }
}
