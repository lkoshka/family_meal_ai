import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:family_meal_ai/database/app_database.dart';
import 'package:family_meal_ai/services/offline_recipe_seeder.dart';

void main() {
  late AppDatabase database;
  late _RecipeBundle bundle;

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    bundle = _RecipeBundle([_recipe('Новое блюдо')]);
  });
  tearDown(() async => database.close());

  test(
    'adds missing recipes beside a family recipe without changing it',
    () async {
      await database.addRecipe(
        name: 'Семейный рецепт',
        description: 'Домашний',
        instructions: 'Как готовит семья.',
        servings: 2,
        caloriesPerServing: 123,
        proteinPerServing: 5,
        fatPerServing: 2,
        carbsPerServing: 10,
      );
      bundle.recipes = jsonEncode([
        _recipe('Семейный рецепт'),
        _recipe('Новое блюдо'),
      ]);
      await OfflineRecipeSeeder.seedIfNeeded(database, bundle: bundle);

      final recipes = await database.getAllRecipes();
      expect(recipes, hasLength(2));
      expect(
        recipes
            .singleWhere((r) => r.name == 'Семейный рецепт')
            .caloriesPerServing,
        123,
      );
      final added = recipes.singleWhere((r) => r.name == 'Новое блюдо');
      expect(added.isBuiltIn, isTrue);
      expect(await database.getRecipeIngredients(added.id), hasLength(1));

      bundle.failOnRecipes = true;
      await OfflineRecipeSeeder.seedIfNeeded(database, bundle: bundle);
      expect(bundle.recipeReads, 1);
    },
  );

  test('invalid ingredient rolls back recipes and import metadata', () async {
    final invalid = _recipe('Ошибка')
      ..['ingredients'] = [
        {..._ingredient(), 'weightGrams': -100},
      ];
    bundle.recipes = jsonEncode([_recipe('Новое блюдо'), invalid]);
    await expectLater(
      OfflineRecipeSeeder.seedIfNeeded(database, bundle: bundle),
      throwsA(isA<FormatException>()),
    );
    expect(await database.getAllRecipes(), isEmpty);
    expect(
      await database.isCatalogMetadataMatching(
        catalogVersion: 'v1',
        source: 'offline_recipes',
        sourceHash: 'fixture',
      ),
      isFalse,
    );
  });

  test('refreshes a built-in recipe in place when catalog changes', () async {
    await OfflineRecipeSeeder.seedIfNeeded(database, bundle: bundle);
    final before = (await database.getAllRecipes()).single;

    final refreshed = _recipe('Новое блюдо')
      ..['caloriesPerServing'] = 88.0
      ..['ingredients'] = [
        {..._ingredient(), 'amount': 150, 'weightGrams': 150},
      ];
    bundle
      ..version = 'v2'
      ..recipes = jsonEncode([refreshed]);

    await OfflineRecipeSeeder.seedIfNeeded(database, bundle: bundle);

    final after = (await database.getAllRecipes()).single;
    expect(after.id, before.id);
    expect(after.caloriesPerServing, 88);
    final ingredients = await database.getRecipeIngredients(after.id);
    expect(ingredients, hasLength(1));
    expect(ingredients.single.amount, 150);
  });

  test('shipped catalog has unique recipes and consistent nutrition', () async {
    final bytes = await File('assets/data/recipe_catalog.json').readAsBytes();
    final manifest = jsonDecode(
      await File('assets/data/recipe_catalog_manifest.json').readAsString(),
    ) as Map<String, dynamic>;
    final records = jsonDecode(utf8.decode(bytes)) as List<dynamic>;
    expect(records.length, greaterThanOrEqualTo(50));
    expect(manifest['recipeCount'], records.length);
    expect(manifest['sourceHash'], sha256.convert(bytes).toString());
    final seen = <String>{};
    for (final entry in records) {
      final recipe = entry as Map<String, dynamic>;
      expect(seen.add((recipe['name'] as String).trim().toLowerCase()), isTrue);
      final servings = recipe['servings'] as int;
      expect(servings, greaterThan(0));
      final ingredients = recipe['ingredients'] as List<dynamic>;
      expect(ingredients.length, greaterThanOrEqualTo(3));
      for (final macro in [
        'caloriesPer100g',
        'proteinPer100g',
        'fatPer100g',
        'carbsPer100g',
      ]) {
        final calculated = ingredients.fold<double>(0, (total, ingredient) {
          final item = ingredient as Map<String, dynamic>;
          expect((item['weightGrams'] as num).toDouble(), greaterThan(0));
          return total +
              (item[macro] as num).toDouble() *
                  (item['weightGrams'] as num).toDouble() /
                  100 /
                  servings;
        });
        final field = macro.replaceFirst('Per100g', 'PerServing');
        expect((recipe[field] as num).toDouble(), closeTo(calculated, 0.011));
      }
    }
  });

  test(
    'imports every shipped recipe when a family already has recipes',
    () async {
      await database.addRecipe(
        name: 'Семейный рецепт',
        servings: 2,
        caloriesPerServing: 100,
        proteinPerServing: 5,
        fatPerServing: 5,
        carbsPerServing: 10,
      );
      bundle.recipes = await File('assets/data/recipe_catalog.json')
          .readAsString();
      final shippedCount = (jsonDecode(bundle.recipes) as List<dynamic>).length;
      await OfflineRecipeSeeder.seedIfNeeded(database, bundle: bundle);
      expect(await database.getRecipeCount(), shippedCount + 1);
      final original = (await database.getAllRecipes()).singleWhere(
        (recipe) => recipe.name == 'Семейный рецепт',
      );
      expect(original.isBuiltIn, isFalse);
      final added = (await database.getAllRecipes()).singleWhere(
        (recipe) => recipe.name == 'Омлет со шпинатом и чеддером',
      );
      expect(await database.getRecipeIngredients(added.id), hasLength(4));
    },
  );
}

Map<String, dynamic> _ingredient() => {
  'name': 'Яйцо',
  'amount': 100,
  'unit': 'г',
  'weightGrams': 100,
  'caloriesPer100g': 143,
  'proteinPer100g': 13,
  'fatPer100g': 10,
  'carbsPer100g': 1,
};

Map<String, dynamic> _recipe(String name) => {
  'name': name,
  'description': 'Описание',
  'instructions': '1. Приготовьте.',
  'prepMinutes': 20,
  'servings': 2,
  'caloriesPerServing': 71.5,
  'proteinPerServing': 6.5,
  'fatPerServing': 5,
  'carbsPerServing': 0.5,
  'dietTypes': 'vegetarian',
  'allergens': 'яйца',
  'ingredients': [_ingredient()],
};

class _RecipeBundle extends CachingAssetBundle {
  _RecipeBundle(List<Map<String, dynamic>> records)
    : recipes = jsonEncode(records);

  String recipes;
  String version = 'v1';
  bool failOnRecipes = false;
  int recipeReads = 0;

  @override
  Future<ByteData> load(String key) =>
      Future<ByteData>.error(UnsupportedError('Use loadString: $key'));

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    if (key == 'assets/data/recipe_catalog_manifest.json') {
      return jsonEncode({
        'catalogVersion': version,
        'source': 'offline_recipes',
        'sourceHash': 'fixture',
      });
    }
    if (key == 'assets/data/recipe_catalog.json') {
      recipeReads++;
      if (failOnRecipes) throw StateError('Should skip recipe asset');
      return recipes;
    }
    throw StateError('Unexpected asset: $key');
  }
}
