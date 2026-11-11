import 'dart:convert';

import 'package:flutter/services.dart';

import '../database/app_database.dart';

/// Adds original, pre-calculated recipes without replacing family data.
class OfflineRecipeSeeder {
  static Future<void> seedIfNeeded(
    AppDatabase database, {
    AssetBundle? bundle,
    String manifestAsset = 'assets/data/recipe_catalog_manifest.json',
    String recipesAsset = 'assets/data/recipe_catalog.json',
  }) async {
    final assets = bundle ?? rootBundle;
    final manifest = jsonDecode(
      await assets.loadString(manifestAsset),
    ) as Map<String, dynamic>;
    final version = manifest['catalogVersion'] as String;
    final source = manifest['source'] as String;
    final hash = manifest['sourceHash'] as String;
    if (source != 'offline_recipes' || version.isEmpty || hash.isEmpty) {
      throw const FormatException('Invalid offline recipe manifest');
    }

    if (await database.isCatalogMetadataMatching(
      catalogVersion: version,
      source: source,
      sourceHash: hash,
    )) {
      return;
    }

    final decoded = jsonDecode(await assets.loadString(recipesAsset));
    if (decoded is! List || decoded.isEmpty) {
      throw const FormatException(
        'Offline recipe catalog must be a non-empty list',
      );
    }

    await database.transaction(() async {
      final existing = {
        for (final recipe in await database.getAllRecipes())
          AppDatabase.normalizeSearchText(recipe.name): recipe,
      };
      final seen = <String>{};
      for (final value in decoded) {
        final item = Map<String, dynamic>.from(value as Map);
        final name = (item['name'] as String).trim();
        final key = AppDatabase.normalizeSearchText(name);
        if (key.isEmpty || !seen.add(key)) {
          throw FormatException('Missing or repeated recipe name: $name');
        }
        final ingredients = item['ingredients'] as List<dynamic>;
        final servings = item['servings'] as int;
        final instructions = (item['instructions'] as String).trim();
        if (ingredients.isEmpty || servings <= 0 || instructions.isEmpty) {
          throw FormatException('Incomplete offline recipe: $name');
        }

        final previous = existing[key];
        late final int recipeId;
        if (previous == null) {
          recipeId = await database.addRecipe(
            name: name,
            description: item['description'] as String,
            instructions: instructions,
            prepMinutes: item['prepMinutes'] as int,
            servings: servings,
            caloriesPerServing: (item['caloriesPerServing'] as num).toDouble(),
            proteinPerServing: (item['proteinPerServing'] as num).toDouble(),
            fatPerServing: (item['fatPerServing'] as num).toDouble(),
            carbsPerServing: (item['carbsPerServing'] as num).toDouble(),
            dietTypes: item['dietTypes'] as String,
            allergens: item['allergens'] as String,
            isBuiltIn: true,
          );
        } else {
          // A family recipe with this name always wins. Only app-provided
          // recipes are refreshed when the bundled catalog version changes.
          if (!previous.isBuiltIn) continue;
          final updated = await database.updateBuiltInRecipe(
            id: previous.id,
            description: item['description'] as String,
            instructions: instructions,
            prepMinutes: item['prepMinutes'] as int,
            servings: servings,
            caloriesPerServing: (item['caloriesPerServing'] as num).toDouble(),
            proteinPerServing: (item['proteinPerServing'] as num).toDouble(),
            fatPerServing: (item['fatPerServing'] as num).toDouble(),
            carbsPerServing: (item['carbsPerServing'] as num).toDouble(),
            dietTypes: item['dietTypes'] as String,
            allergens: item['allergens'] as String,
          );
          if (updated != 1) {
            throw FormatException('Cannot refresh offline recipe: $name');
          }
          recipeId = previous.id;
          await database.deleteRecipeIngredients(recipeId);
        }

        for (final value in ingredients) {
          final ingredient = Map<String, dynamic>.from(value as Map);
          final weight = (ingredient['weightGrams'] as num).toDouble();
          if (weight <= 0 || !weight.isFinite) {
            throw FormatException('Invalid ingredient weight in: $name');
          }
          await database.addRecipeIngredient(
            recipeId: recipeId,
            name: ingredient['name'] as String,
            amount: (ingredient['amount'] as num).toDouble(),
            unit: ingredient['unit'] as String,
            weightGrams: weight,
            caloriesPer100g: (ingredient['caloriesPer100g'] as num).toDouble(),
            proteinPer100g: (ingredient['proteinPer100g'] as num).toDouble(),
            fatPer100g: (ingredient['fatPer100g'] as num).toDouble(),
            carbsPer100g: (ingredient['carbsPer100g'] as num).toDouble(),
          );
        }
      }
      await database.saveCatalogMetadata(
        catalogVersion: version,
        source: source,
        sourceHash: hash,
      );
    });
  }
}
