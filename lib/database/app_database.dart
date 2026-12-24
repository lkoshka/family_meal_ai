import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

class Families extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text()();

  DateTimeColumn get createdAt => dateTime()();
}

class FamilyMembers extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get familyId => integer()();

  TextColumn get name => text()();

  DateTimeColumn get birthDate => dateTime().nullable()();

  TextColumn get gender => text().nullable()();

  RealColumn get heightCm => real().nullable()();

  RealColumn get weightKg => real().nullable()();

  TextColumn get goal => text().nullable()();

  TextColumn get activity => text().nullable()();

  TextColumn get dietType => text().nullable()();

  TextColumn get allergies => text().nullable()();

  TextColumn get intolerances => text().nullable()();

  TextColumn get dislikedFoods => text().nullable()();

  TextColumn get likedFoods => text().nullable()();

  TextColumn get preferences => text().nullable()();
}

class PantryProducts extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get familyId => integer()();

  TextColumn get name => text()();

  TextColumn get amount => text()();

  TextColumn get unit => text()();

  RealColumn get weightGrams => real().nullable()();
  DateTimeColumn get expirationDate => dateTime().nullable()();
}

@TableIndex(
  name: 'food_products_normalized_name_idx',
  columns: {#normalizedName},
)
@TableIndex(
  name: 'food_products_normalized_name_en_idx',
  columns: {#normalizedNameEn},
)
@TableIndex(
  name: 'food_products_source_source_id_idx',
  columns: {#source, #sourceId},
)
class FoodProducts extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text().unique()();

  TextColumn get nameEn => text().nullable()();

  TextColumn get normalizedName => text().withDefault(const Constant(''))();

  TextColumn get normalizedNameEn => text().nullable()();

  TextColumn get state => text()();

  TextColumn get category => text().withDefault(const Constant(''))();

  TextColumn get source => text().withDefault(const Constant(''))();

  TextColumn get sourceId => text().nullable()();

  RealColumn get caloriesPer100g => real()();

  RealColumn get proteinPer100g => real()();

  RealColumn get fatPer100g => real()();

  RealColumn get carbsPer100g => real()();

  RealColumn get gramsPerMl => real().nullable()();
}

@TableIndex(
  name: 'food_product_aliases_normalized_alias_idx',
  columns: {#normalizedAlias},
)
@TableIndex(
  name: 'food_product_aliases_food_product_id_idx',
  columns: {#foodProductId},
)
class FoodProductAliases extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get foodProductId => integer()();

  TextColumn get alias => text().unique()();

  TextColumn get normalizedAlias => text().withDefault(const Constant(''))();

  TextColumn get locale => text().withDefault(const Constant('ru'))();
}

@TableIndex(
  name: 'unknown_food_products_normalized_name_idx',
  columns: {#normalizedName},
)
@TableIndex(name: 'unknown_food_products_status_idx', columns: {#status})
@TableIndex(
  name: 'unknown_food_products_resolved_food_product_id_idx',
  columns: {#resolvedFoodProductId},
)
class UnknownFoodProducts extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text().unique()();

  TextColumn get normalizedName => text().withDefault(const Constant(''))();

  TextColumn get status => text().withDefault(const Constant('pending'))();

  IntColumn get resolvedFoodProductId => integer().nullable()();

  DateTimeColumn get firstSeenAt => dateTime()();
}

class CatalogMetadata extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get catalogVersion => text()();

  DateTimeColumn get importedAt => dateTime()();

  TextColumn get source => text()();

  TextColumn get sourceHash => text()();
}

class Recipes extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text()();

  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get instructions => text().withDefault(const Constant(''))();

  IntColumn get prepMinutes => integer().nullable()();
  IntColumn get servings => integer().withDefault(const Constant(1))();

  RealColumn get caloriesPerServing => real()();

  RealColumn get proteinPerServing => real()();

  RealColumn get fatPerServing => real()();

  RealColumn get carbsPerServing => real()();

  TextColumn get dietTypes => text().nullable()();

  TextColumn get allergens => text().nullable()();

  BoolColumn get isBuiltIn => boolean().withDefault(const Constant(false))();
}

class RecipeIngredients extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get recipeId => integer()();

  TextColumn get name => text()();

  RealColumn get amount => real()();

  TextColumn get unit => text()();

  RealColumn get weightGrams => real().nullable()();
  RealColumn get caloriesPer100g => real().nullable()();

  RealColumn get proteinPer100g => real().nullable()();

  RealColumn get fatPer100g => real().nullable()();

  RealColumn get carbsPer100g => real().nullable()();
}

@DriftDatabase(
  tables: [
    Families,
    FamilyMembers,
    PantryProducts,
    FoodProducts,
    FoodProductAliases,
    UnknownFoodProducts,
    CatalogMetadata,
    Recipes,
    RecipeIngredients,
  ],
)
class AppDatabase extends _$AppDatabase {
  static AppDatabase? _instance;

  factory AppDatabase() {
    return _instance ??= AppDatabase._internal();
  }

  AppDatabase._internal() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  Future<void> close() async {
    if (identical(_instance, this)) {
      _instance = null;
    }

    await super.close();
  }

  @override
  int get schemaVersion => 16;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.createTable(families);
        await m.createTable(familyMembers);
        await m.addColumn(pantryProducts, pantryProducts.familyId);
      }

      if (from < 3) {
        await m.addColumn(familyMembers, familyMembers.birthDate);
        await m.addColumn(familyMembers, familyMembers.gender);
        await m.addColumn(familyMembers, familyMembers.heightCm);
        await m.addColumn(familyMembers, familyMembers.weightKg);
        await m.addColumn(familyMembers, familyMembers.goal);
        await m.addColumn(familyMembers, familyMembers.activity);
        await m.addColumn(familyMembers, familyMembers.dietType);
        await m.addColumn(familyMembers, familyMembers.allergies);
        await m.addColumn(familyMembers, familyMembers.intolerances);
        await m.addColumn(familyMembers, familyMembers.dislikedFoods);
        await m.addColumn(familyMembers, familyMembers.likedFoods);
        await m.addColumn(familyMembers, familyMembers.preferences);
      }
      if (from < 4) {
        await m.createTable(recipes);
        await m.createTable(recipeIngredients);
      }
      if (from < 5) {
        await m.addColumn(recipes, recipes.instructions);
        await m.addColumn(recipes, recipes.prepMinutes);
      }
      if (from < 6) {
        await m.addColumn(recipeIngredients, recipeIngredients.caloriesPer100g);
        await m.addColumn(recipeIngredients, recipeIngredients.proteinPer100g);
        await m.addColumn(recipeIngredients, recipeIngredients.fatPer100g);
        await m.addColumn(recipeIngredients, recipeIngredients.carbsPer100g);
      }

      if (from < 8) {
        await m.addColumn(recipeIngredients, recipeIngredients.weightGrams);
      }

      if (from < 9) {
        await m.createTable(foodProducts);
      }

      if (from < 10) {
        await m.addColumn(foodProducts, foodProducts.category);
      }

      if (from < 11) {
        await m.addColumn(foodProducts, foodProducts.source);
      }

      if (from < 12) {
        await m.addColumn(foodProducts, foodProducts.sourceId);
      }

      if (from < 13) {
        await m.createTable(foodProductAliases);
      }

      if (from < 14) {
        await m.createTable(unknownFoodProducts);
      }

      if (from < 15) {
        await m.addColumn(
          unknownFoodProducts,
          unknownFoodProducts.resolvedFoodProductId,
        );
      }

      if (from < 16) {
        await m.createTable(catalogMetadata);

        await m.addColumn(foodProducts, foodProducts.nameEn);
        await m.addColumn(foodProducts, foodProducts.normalizedName);
        await m.addColumn(foodProducts, foodProducts.normalizedNameEn);

        await m.addColumn(
          foodProductAliases,
          foodProductAliases.normalizedAlias,
        );
        await m.addColumn(foodProductAliases, foodProductAliases.locale);

        await m.addColumn(
          unknownFoodProducts,
          unknownFoodProducts.normalizedName,
        );

        await _backfillNormalizedCatalogFields();

        await m.createIndex(foodProductsNormalizedNameIdx);
        await m.createIndex(foodProductsNormalizedNameEnIdx);
        await m.createIndex(foodProductsSourceSourceIdIdx);
        await m.createIndex(foodProductAliasesNormalizedAliasIdx);
        await m.createIndex(foodProductAliasesFoodProductIdIdx);
        await m.createIndex(unknownFoodProductsNormalizedNameIdx);
        await m.createIndex(unknownFoodProductsStatusIdx);
        await m.createIndex(unknownFoodProductsResolvedFoodProductIdIdx);
      }
    },
  );

  Future<List<FoodProduct>> getAllFoodProducts() {
    return select(foodProducts).get();
  }

  Future<CatalogMetadataData?> getLatestCatalogMetadata() {
    return (select(catalogMetadata)
          ..orderBy([(table) => OrderingTerm.desc(table.id)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<bool> isCatalogMetadataMatching({
    required String catalogVersion,
    required String source,
    required String sourceHash,
  }) async {
    final metadata =
        await (select(catalogMetadata)
              ..where((table) => table.source.equals(source))
              ..orderBy([(table) => OrderingTerm.desc(table.id)])
              ..limit(1))
            .getSingleOrNull();

    return metadata?.catalogVersion == catalogVersion &&
        metadata?.source == source &&
        metadata?.sourceHash == sourceHash;
  }

  Future<int> saveCatalogMetadata({
    required String catalogVersion,
    required String source,
    required String sourceHash,
  }) {
    return into(catalogMetadata).insert(
      CatalogMetadataCompanion.insert(
        catalogVersion: catalogVersion,
        importedAt: DateTime.now(),
        source: source,
        sourceHash: sourceHash,
      ),
    );
  }

  static String normalizeSearchText(String value) {
    final trimmed = value.trim();
    final collapsed = trimmed.replaceAll(RegExp(r'\s+'), ' ');
    return collapsed.toLowerCase();
  }

  Future<void> _backfillNormalizedCatalogFields() async {
    final products = await select(foodProducts).get();

    for (final product in products) {
      final normalizedName = normalizeSearchText(product.name);
      final normalizedNameEn = product.nameEn == null
          ? null
          : normalizeSearchText(product.nameEn!);

      if (product.normalizedName.isEmpty ||
          product.normalizedName != normalizedName ||
          (product.normalizedNameEn == null && normalizedNameEn != null) ||
          (product.normalizedNameEn != null &&
              product.normalizedNameEn != normalizedNameEn)) {
        await (update(
          foodProducts,
        )..where((table) => table.id.equals(product.id))).write(
          FoodProductsCompanion(
            normalizedName: Value(normalizedName),
            normalizedNameEn: Value(normalizedNameEn),
          ),
        );
      }
    }

    final aliases = await select(foodProductAliases).get();

    for (final aliasRow in aliases) {
      final normalizedAlias = normalizeSearchText(aliasRow.alias);
      final locale = aliasRow.locale.isEmpty ? 'ru' : aliasRow.locale;

      if (aliasRow.normalizedAlias.isEmpty ||
          aliasRow.normalizedAlias != normalizedAlias ||
          aliasRow.locale != locale) {
        await (update(
          foodProductAliases,
        )..where((table) => table.id.equals(aliasRow.id))).write(
          FoodProductAliasesCompanion(
            normalizedAlias: Value(normalizedAlias),
            locale: Value(locale),
          ),
        );
      }
    }

    final unknownProducts = await select(unknownFoodProducts).get();

    for (final unknown in unknownProducts) {
      final normalizedName = normalizeSearchText(unknown.name);

      if (unknown.normalizedName.isEmpty ||
          unknown.normalizedName != normalizedName) {
        await (update(
          unknownFoodProducts,
        )..where((table) => table.id.equals(unknown.id))).write(
          UnknownFoodProductsCompanion(normalizedName: Value(normalizedName)),
        );
      }
    }
  }

  Future<FoodProduct?> getFoodProductByName(String name) async {
    final normalizedName = normalizeSearchText(name);

    return (select(foodProducts)
          ..where(
            (table) =>
                table.normalizedName.equals(normalizedName) |
                table.normalizedNameEn.equals(normalizedName),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  Future<FoodProduct?> getFoodProductByCatalogId({
    required String source,
    required String sourceId,
  }) {
    return (select(foodProducts)
          ..where(
            (table) =>
                table.source.equals(source) & table.sourceId.equals(sourceId),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  Future<FoodProduct?> getFoodProductByExactName(String name) {
    return (select(foodProducts)
          ..where((table) => table.name.equals(name))
          ..limit(1))
        .getSingleOrNull();
  }

  Future<List<FoodProduct>> getFoodProductsByExactNames(
    List<String> names,
  ) async {
    if (names.isEmpty) return const [];
    final products = await (select(
      foodProducts,
    )..where((table) => table.name.isIn(names))).get();
    final byName = {for (final product in products) product.name: product};
    return [for (final name in names) ?byName[name]];
  }

  Future<List<FoodProduct>> searchFoodProducts(
    String query, {
    int limit = 20,
    Iterable<String>? restrictToNames,
  }) async {
    final normalized = normalizeSearchText(query);
    if (normalized.length < 2 || limit < 1) {
      return const <FoodProduct>[];
    }
    // Remove LIKE wildcards from user input. The query remains a bound SQL value.
    final literal = normalized.replaceAll(RegExp(r'[%_]'), '');
    if (literal.length < 2) {
      return const <FoodProduct>[];
    }
    Expression<bool> matches($FoodProductsTable table, String pattern) {
      final match =
          table.normalizedName.like(pattern) |
          table.normalizedNameEn.like(pattern);
      return restrictToNames == null
          ? match
          : match & table.name.isIn(restrictToNames);
    }

    final starts =
        await (select(foodProducts)
              ..where((table) => matches(table, '$literal%'))
              ..orderBy([(table) => OrderingTerm.asc(table.normalizedName)])
              ..limit(limit))
            .get();
    if (starts.length >= limit) {
      return starts;
    }
    final contains =
        await (select(foodProducts)
              ..where((table) => matches(table, '%$literal%'))
              ..orderBy([(table) => OrderingTerm.asc(table.normalizedName)])
              ..limit(limit + starts.length))
            .get();
    final seen = starts.map((product) => product.id).toSet();
    return [
      ...starts,
      ...contains
          .where((product) => seen.add(product.id))
          .take(limit - starts.length),
    ];
  }

  Future<int> addFoodProduct({
    required String name,
    required String state,
    required String category,
    required String source,
    String? sourceId,
    String? nameEn,
    required double caloriesPer100g,
    required double proteinPer100g,
    required double fatPer100g,
    required double carbsPer100g,
    double? gramsPerMl,
  }) {
    final normalizedName = normalizeSearchText(name);
    final normalizedNameEn = nameEn == null
        ? null
        : normalizeSearchText(nameEn);

    return into(foodProducts).insert(
      FoodProductsCompanion.insert(
        name: name,
        nameEn: Value(nameEn),
        normalizedName: Value(normalizedName),
        normalizedNameEn: Value(normalizedNameEn),
        state: state,
        category: Value(category),
        source: Value(source),
        sourceId: Value(sourceId),
        caloriesPer100g: caloriesPer100g,
        proteinPer100g: proteinPer100g,
        fatPer100g: fatPer100g,
        carbsPer100g: carbsPer100g,
        gramsPerMl: Value(gramsPerMl),
      ),
    );
  }

  Future<int> updateFoodProduct({
    required int id,
    required String state,
    required String category,
    required String source,
    String? sourceId,
    String? nameEn,
    required double caloriesPer100g,
    required double proteinPer100g,
    required double fatPer100g,
    required double carbsPer100g,
    double? gramsPerMl,
  }) {
    final normalizedNameEn = nameEn == null
        ? null
        : normalizeSearchText(nameEn);

    return (update(foodProducts)..where((table) => table.id.equals(id))).write(
      FoodProductsCompanion(
        nameEn: nameEn == null ? const Value.absent() : Value(nameEn),
        normalizedNameEn: nameEn == null
            ? const Value.absent()
            : Value(normalizedNameEn),
        state: Value(state),
        category: Value(category),
        source: Value(source),
        sourceId: Value(sourceId),
        caloriesPer100g: Value(caloriesPer100g),
        proteinPer100g: Value(proteinPer100g),
        fatPer100g: Value(fatPer100g),
        carbsPer100g: Value(carbsPer100g),
        gramsPerMl: Value(gramsPerMl),
      ),
    );
  }

  Future<int> addFoodProductAlias({
    required int foodProductId,
    required String alias,
    String locale = 'ru',
  }) {
    return into(foodProductAliases).insert(
      FoodProductAliasesCompanion.insert(
        foodProductId: foodProductId,
        alias: alias,
        normalizedAlias: Value(normalizeSearchText(alias)),
        locale: Value(locale),
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<FoodProduct?> getFoodProductByAlias(String alias) async {
    final normalizedAlias = normalizeSearchText(alias);

    final aliasRecord =
        await (select(foodProductAliases)
              ..where((table) => table.normalizedAlias.equals(normalizedAlias))
              ..limit(1))
            .getSingleOrNull();

    if (aliasRecord == null) {
      return null;
    }

    return (select(foodProducts)
          ..where((table) => table.id.equals(aliasRecord.foodProductId))
          ..limit(1))
        .getSingleOrNull();
  }

  Future<FoodProduct?> getFoodProductByNameOrAlias(String name) async {
    final direct = await getFoodProductByName(name);

    if (direct != null) {
      return direct;
    }

    return getFoodProductByAlias(name);
  }

  Future<int?> addUnknownFoodProductIfNeeded(String name) async {
    final normalizedName = normalizeSearchText(name);
    final unknowns =
        await (select(unknownFoodProducts)
              ..where((table) => table.normalizedName.equals(normalizedName))
              ..limit(1))
            .get();

    if (unknowns.isNotEmpty) {
      return null;
    }

    return into(unknownFoodProducts).insert(
      UnknownFoodProductsCompanion.insert(
        name: name.trim(),
        normalizedName: Value(normalizedName),
        firstSeenAt: DateTime.now(),
      ),
    );
  }

  Future<List<UnknownFoodProduct>> getAllUnknownFoodProducts() {
    return select(unknownFoodProducts).get();
  }

  Future<int> markUnknownFoodProductResolved({
    required int unknownFoodProductId,
    required int foodProductId,
  }) {
    return (update(
      unknownFoodProducts,
    )..where((table) => table.id.equals(unknownFoodProductId))).write(
      UnknownFoodProductsCompanion(
        status: const Value('resolved'),
        resolvedFoodProductId: Value(foodProductId),
      ),
    );
  }

  Future<List<Family>> getAllFamilies() {
    return select(families).get();
  }

  Future<Family?> getFirstFamily() async {
    final result =
        await (select(families)
              ..orderBy([
                (table) =>
                    OrderingTerm(expression: table.id, mode: OrderingMode.asc),
              ])
              ..limit(1))
            .get();

    return result.isEmpty ? null : result.first;
  }

  Future<int> createFamily(String name) {
    return into(
      families,
    ).insert(FamiliesCompanion.insert(name: name, createdAt: DateTime.now()));
  }

  Future<int> addFamilyMember({required int familyId, required String name}) {
    return into(familyMembers)
        .insert(FamilyMembersCompanion.insert(familyId: familyId, name: name));
  }

  Future<List<FamilyMember>> getFamilyMembers(int familyId) {
    return (select(familyMembers)
          ..where((table) => table.familyId.equals(familyId))
          ..orderBy([
            (table) =>
                OrderingTerm(expression: table.id, mode: OrderingMode.asc),
          ]))
        .get();
  }

  Future<FamilyMember?> getFamilyMember(int id) {
    return (select(
      familyMembers,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<bool> updateFamilyMember({
    required int id,
    required String name,
    DateTime? birthDate,
    String? gender,
    double? heightCm,
    double? weightKg,
    String? goal,
    String? activity,
    String? dietType,
    String? allergies,
    String? intolerances,
    String? dislikedFoods,
    String? likedFoods,
    String? preferences,
  }) async {
    final changedRows =
        await (update(
          familyMembers,
        )..where((table) => table.id.equals(id))).write(
          FamilyMembersCompanion(
            name: Value(name),
            birthDate: birthDate != null
                ? Value(birthDate)
                : const Value.absent(),
            gender: gender != null ? Value(gender) : const Value.absent(),
            heightCm: heightCm != null ? Value(heightCm) : const Value.absent(),
            weightKg: weightKg != null ? Value(weightKg) : const Value.absent(),
            goal: goal != null ? Value(goal) : const Value.absent(),
            activity: activity != null ? Value(activity) : const Value.absent(),
            dietType: dietType != null ? Value(dietType) : const Value.absent(),
            allergies: allergies != null
                ? Value(allergies)
                : const Value.absent(),
            intolerances: intolerances != null
                ? Value(intolerances)
                : const Value.absent(),
            dislikedFoods: dislikedFoods != null
                ? Value(dislikedFoods)
                : const Value.absent(),
            likedFoods: likedFoods != null
                ? Value(likedFoods)
                : const Value.absent(),
            preferences: preferences != null
                ? Value(preferences)
                : const Value.absent(),
          ),
        );

    return changedRows > 0;
  }

  Future<int> deleteFamilyMember(int id) {
    return (delete(familyMembers)..where((table) => table.id.equals(id))).go();
  }

  Future<List<PantryProduct>> getAllProducts(int familyId) {
    return (select(
      pantryProducts,
    )..where((table) => table.familyId.equals(familyId))).get();
  }

  Future<int> addProduct({
    required int familyId,
    required String name,
    required String amount,
    required String unit,
    DateTime? expirationDate,
    double? weightGrams,
  }) {
    return into(pantryProducts).insert(
      PantryProductsCompanion.insert(
        familyId: familyId,
        name: name,
        amount: amount,
        unit: unit,
        weightGrams: Value(weightGrams),
        expirationDate: Value(expirationDate),
      ),
    );
  }

  Future<int> deleteProduct(int id) {
    return (delete(pantryProducts)..where((table) => table.id.equals(id))).go();
  }

  Future<int> addRecipe({
    required String name,
    String description = '',
    String instructions = '',
    int? prepMinutes,
    int servings = 1,
    required double caloriesPerServing,
    required double proteinPerServing,
    required double fatPerServing,
    required double carbsPerServing,
    String? dietTypes,
    String? allergens,
    bool isBuiltIn = false,
  }) {
    return into(recipes).insert(
      RecipesCompanion.insert(
        name: name,
        description: Value(description),
        instructions: Value(instructions),
        prepMinutes: Value(prepMinutes),
        servings: Value(servings),
        caloriesPerServing: caloriesPerServing,
        proteinPerServing: proteinPerServing,
        fatPerServing: fatPerServing,
        carbsPerServing: carbsPerServing,
        dietTypes: Value(dietTypes),
        allergens: Value(allergens),
        isBuiltIn: Value(isBuiltIn),
      ),
    );
  }

  Future<int> addRecipeIngredient({
    required int recipeId,
    required String name,
    required double amount,
    required String unit,
    double? weightGrams,
    double? caloriesPer100g,
    double? proteinPer100g,
    double? fatPer100g,
    double? carbsPer100g,
  }) {
    return into(recipeIngredients).insert(
      RecipeIngredientsCompanion.insert(
        recipeId: recipeId,
        name: name,
        amount: amount,
        unit: unit,
        weightGrams: Value(weightGrams),
        caloriesPer100g: Value(caloriesPer100g),
        proteinPer100g: Value(proteinPer100g),
        fatPer100g: Value(fatPer100g),
        carbsPer100g: Value(carbsPer100g),
      ),
    );
  }

  Future<int> updateRecipeDetails({
    required int id,
    required String description,
    required String instructions,
    int? prepMinutes,
    String? dietTypes,
    String? allergens,
  }) {
    return (update(recipes)..where((table) => table.id.equals(id))).write(
      RecipesCompanion(
        description: Value(description),
        instructions: Value(instructions),
        prepMinutes: Value(prepMinutes),
        dietTypes: Value(dietTypes),
        allergens: Value(allergens),
      ),
    );
  }

  /// Refreshes an app-provided recipe without changing its id. User-created
  /// recipes are protected by the isBuiltIn predicate.
  Future<int> updateBuiltInRecipe({
    required int id,
    required String description,
    required String instructions,
    required int prepMinutes,
    required int servings,
    required double caloriesPerServing,
    required double proteinPerServing,
    required double fatPerServing,
    required double carbsPerServing,
    required String dietTypes,
    required String allergens,
  }) {
    return (update(
          recipes,
        )..where((table) => table.id.equals(id) & table.isBuiltIn.equals(true)))
        .write(
          RecipesCompanion(
            description: Value(description),
            instructions: Value(instructions),
            prepMinutes: Value(prepMinutes),
            servings: Value(servings),
            caloriesPerServing: Value(caloriesPerServing),
            proteinPerServing: Value(proteinPerServing),
            fatPerServing: Value(fatPerServing),
            carbsPerServing: Value(carbsPerServing),
            dietTypes: Value(dietTypes),
            allergens: Value(allergens),
          ),
        );
  }

  Future<List<Recipe>> getAllRecipes() {
    return (select(recipes)..orderBy([
          (table) =>
              OrderingTerm(expression: table.name, mode: OrderingMode.asc),
        ]))
        .get();
  }

  Future<Recipe?> getRecipe(int id) {
    return (select(
      recipes,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<List<RecipeIngredient>> getRecipeIngredients(int recipeId) {
    return (select(recipeIngredients)
          ..where((table) => table.recipeId.equals(recipeId))
          ..orderBy([
            (table) =>
                OrderingTerm(expression: table.id, mode: OrderingMode.asc),
          ]))
        .get();
  }

  Future<int> updateRecipeIngredientNutrition({
    required int id,
    double? weightGrams,
    double? caloriesPer100g,
    double? proteinPer100g,
    double? fatPer100g,
    double? carbsPer100g,
  }) {
    return (update(
      recipeIngredients,
    )..where((table) => table.id.equals(id))).write(
      RecipeIngredientsCompanion(
        weightGrams: Value(weightGrams),
        caloriesPer100g: Value(caloriesPer100g),
        proteinPer100g: Value(proteinPer100g),
        fatPer100g: Value(fatPer100g),
        carbsPer100g: Value(carbsPer100g),
      ),
    );
  }

  Future<int> deleteRecipeIngredients(int recipeId) {
    return (delete(
      recipeIngredients,
    )..where((table) => table.recipeId.equals(recipeId))).go();
  }

  Future<int> deleteRecipe(int id) async {
    await (delete(
      recipeIngredients,
    )..where((table) => table.recipeId.equals(id))).go();

    return (delete(recipes)..where((table) => table.id.equals(id))).go();
  }

  Future<int> getRecipeCount() async {
    final countExpression = recipes.id.count();

    final query = selectOnly(recipes)..addColumns([countExpression]);

    final row = await query.getSingle();

    return row.read(countExpression) ?? 0;
  }
}

DatabaseConnection _openConnection() {
  return driftDatabase(
    name: 'family_meal_ai',
    web: DriftWebOptions(
      sqlite3Wasm: Uri.parse('sqlite3.wasm'),
      driftWorker: Uri.parse('drift_worker.js'),
    ),
  );
}
