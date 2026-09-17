import 'dart:convert';

import 'package:flutter/services.dart';

import '../database/app_database.dart';

class FoodProductSeeder {
  static Future<void> seedIfNeeded(
    AppDatabase database, {
    AssetBundle? bundle,
    String manifestAsset = 'assets/data/food_catalog_manifest.json',
    String productsAsset = 'assets/data/food_products.json',
  }) async {
    final assets = bundle ?? rootBundle;
    final manifestString = await assets.loadString(manifestAsset);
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

    final jsonString = await assets.loadString(productsAsset);
    final List<dynamic> products = jsonDecode(jsonString);

    await database.transaction(() async {
      // Read existing records once; 8,000 individual lookup queries would make
      // the first offline import unnecessarily slow.
      final existingProducts = await database.getAllFoodProducts();
      final existingByName = {
        for (final item in existingProducts)
          AppDatabase.normalizeSearchText(item.name): item,
      };
      final existingById = {
        for (final item in existingProducts)
          if (item.sourceId != null) '${item.source}:${item.sourceId}': item,
      };
      final seenNames = <String>{};
      final seenIds = <String>{};
      for (final item in products) {
        final product = item as Map<String, dynamic>;
        final name = product['name'] as String;
        final nameEn = product['nameEn'] as String?;
        final productSource = product['source'] as String;
        final sourceId = product['sourceId'] as String?;
        final normalizedName = AppDatabase.normalizeSearchText(name);
        if (!seenNames.add(normalizedName)) {
          throw FormatException('Duplicate catalog name: $name');
        }
        if (sourceId != null && !seenIds.add('$productSource:$sourceId')) {
          throw FormatException('Duplicate catalog ID: $productSource:$sourceId');
        }
        final byId = sourceId == null
            ? null
            : existingById['$productSource:$sourceId'];
        final byName = existingByName[normalizedName];

        // A user or another catalog may own this name. Never replace its data.
        if (byName != null &&
            (byName.source != productSource ||
                byName.sourceId != sourceId)) {
          continue;
        }
        final existing = byId ?? byName;

        late final int foodProductId;

        if (existing != null) {
          foodProductId = existing.id;

          await database.updateFoodProduct(
            id: existing.id,
            state: product['state'] as String,
            category: product['category'] as String,
            source: productSource,
            sourceId: sourceId,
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
            source: productSource,
            sourceId: sourceId,
            caloriesPer100g: (product['caloriesPer100g'] as num).toDouble(),
            proteinPer100g: (product['proteinPer100g'] as num).toDouble(),
            fatPer100g: (product['fatPer100g'] as num).toDouble(),
            carbsPer100g: (product['carbsPer100g'] as num).toDouble(),
            gramsPerMl: (product['gramsPerMl'] as num?)?.toDouble(),
          );
          // Incoming asset names and source IDs are unique; no further lookups
          // are needed for records inserted in this transaction.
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
