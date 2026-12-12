import 'dart:convert';

import 'package:family_meal_ai/localization/app_material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../services/daily_menu_balancer.dart';
import '../services/family_meal_compatibility_service.dart';
import '../services/ingredient_quantity_formatter.dart';
import '../services/light_snack_catalog.dart';
import '../services/nutrition_calculator.dart';
import '../services/pantry_nutrition.dart';
import '../services/profile_change_tracker.dart';
import '../services/recipe_image.dart';
import '../services/weekly_auto_planner.dart';
import '../services/weekly_meal_plan.dart';
import '../theme/app_theme.dart';

class WeeklyPlanScreen extends StatefulWidget {
  const WeeklyPlanScreen({super.key, required this.familyId});
  final int familyId;

  @override
  State<WeeklyPlanScreen> createState() => _WeeklyPlanScreenState();
}

class _WeeklyPlanScreenState extends State<WeeklyPlanScreen> {
  final AppDatabase _database = AppDatabase();
  final ProfileChangeTracker _profileChangeTracker = ProfileChangeTracker();
  final ScrollController _menuScrollController = ScrollController();
  final List<GlobalKey> _menuDayKeys = List.generate(7, (_) => GlobalKey());
  final ScrollController _shoppingScrollController = ScrollController();
  final _recipes = <int, Recipe>{};
  final _ingredients = <int, List<RecipeIngredient>>{};
  final _ingredientNutrition = <String, PlannedIngredient>{};
  List<FamilyMember> _members = [];
  List<PantryProduct> _pantry = [];
  late DateTime _weekStart = WeeklyMealPlan.weekStart(
    DateTime.now(),
    firstWeekday: DateTime.sunday,
  );
  WeeklyMealPlan? _plan;
  WeeklyMealSchedule? _mealSchedule;
  PendingProfileChanges? _profileChanges;
  Future<void> _pendingSave = Future<void>.value();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _menuScrollController.dispose();
    _shoppingScrollController.dispose();
    super.dispose();
  }

  Widget _brandScrollbar({
    required ScrollController controller,
    required Widget child,
  }) {
    final persistent = AppBreakpoints.showsPersistentScrollbar(context);
    return ScrollbarTheme(
      data: ScrollbarTheme.of(context).copyWith(
        thumbColor: const WidgetStatePropertyAll(BrandColors.champagne),
        trackColor: WidgetStatePropertyAll(
          BrandColors.emeraldLight.withValues(alpha: .72),
        ),
        trackBorderColor: WidgetStatePropertyAll(
          BrandColors.champagne.withValues(alpha: .38),
        ),
        thickness: WidgetStatePropertyAll(persistent ? 10 : 5),
        radius: const Radius.circular(12),
      ),
      child: Scrollbar(
        controller: controller,
        thumbVisibility: persistent,
        trackVisibility: persistent,
        interactive: persistent,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: child,
        ),
      ),
    );
  }

  Future<void> _load() async {
    try {
      final recipes = await _database.getAllRecipes();
      final members = await _database.getFamilyMembers(widget.familyId);
      final pantry = await _database.getAllProducts(widget.familyId);
      final ingredients = <int, List<RecipeIngredient>>{};
      final nutrition = <String, PlannedIngredient>{};
      for (final recipe in recipes) {
        final rows = await _database.getRecipeIngredients(recipe.id);
        ingredients[recipe.id] = rows;
        for (final item in rows) {
          if (item.weightGrams != null &&
              item.caloriesPer100g != null &&
              item.proteinPer100g != null &&
              item.fatPer100g != null &&
              item.carbsPer100g != null) {
            nutrition.putIfAbsent(
              WeeklyShoppingCalculator.normalize(item.name),
              () => _planned(item, recipe.servings),
            );
          }
        }
      }
      final plan = await _readWeek(_weekStart);
      final schedule = await _readSchedule(members);
      final profileChanges = await _profileChangeTracker.pendingForWeek(
        familyId: widget.familyId,
        monday: _weekStart,
      );
      if (!mounted) return;
      setState(() {
        _recipes.addEntries(
          recipes.map((recipe) => MapEntry(recipe.id, recipe)),
        );
        _ingredients.addAll(ingredients);
        for (final snack in LightSnackCatalog.entries) {
          _recipes[snack.recipe.id] = snack.recipe;
          _ingredients[snack.recipe.id] = [snack.ingredient];
        }
        _ingredientNutrition.addAll(nutrition);
        _members = members;
        _pantry = pantry;
        _plan = plan;
        _mealSchedule = schedule;
        _profileChanges = profileChanges;
        _loading = false;
      });
      final clamped = _clampLegacyPortions();
      if (clamped) {
        for (var day = 0; day < 7; day++) {
          _clearDayAdditions(day);
          _balanceDayInPlace(day);
          _addDayExtras(day);
        }
      }
      final adapted = profileChanges == null
          ? _applyAutomaticPlanReplacements()
          : false;
      if (clamped || adapted) {
        _save();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  Future<WeeklyMealPlan> _readWeek(DateTime sunday) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(
      WeeklyMealPlan.storageKey(widget.familyId, sunday),
    );
    if (saved != null) return WeeklyMealPlan.decode(saved, sunday);

    String? legacyPlan(int offset) => prefs.getString(
      WeeklyMealPlan.storageKey(
        widget.familyId,
        DateUtils.addDaysToDate(sunday, offset),
      ),
    );
    return WeeklyMealPlan.fromMondayWeeks(
      sunday,
      previousWeek: legacyPlan(-6),
      followingWeek: legacyPlan(1),
    );
  }

  Future<WeeklyMealSchedule> _readSchedule(List<FamilyMember> members) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(
      WeeklyMealSchedule.storageKey(widget.familyId),
    );
    final ids = members.map((member) => member.id);
    return saved == null
        ? WeeklyMealSchedule.defaults(ids)
        : WeeklyMealSchedule.decode(saved, ids);
  }

  Future<void> _saveSchedule() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = await prefs.setString(
        WeeklyMealSchedule.storageKey(widget.familyId),
        _mealSchedule!.encode(),
      );
      if (!saved) {
        throw StateError('Не удалось сохранить режим питания');
      }
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _changeWeek(int weeks) async {
    await _pendingSave;
    final sunday = DateUtils.addDaysToDate(_weekStart, weeks * 7);
    try {
      final plan = await _readWeek(sunday);
      final profileChanges = await _profileChangeTracker.pendingForWeek(
        familyId: widget.familyId,
        monday: sunday,
      );
      if (!mounted) return;
      setState(() {
        _weekStart = sunday;
        _plan = plan;
        _profileChanges = profileChanges;
      });
      if (_menuScrollController.hasClients) {
        _menuScrollController.jumpTo(0);
      }
      final clamped = _clampLegacyPortions();
      final adapted = profileChanges == null
          ? _applyAutomaticPlanReplacements()
          : false;
      if (clamped || adapted) {
        _save();
      }
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  void _save() {
    final key = WeeklyMealPlan.storageKey(widget.familyId, _weekStart);
    final snapshot = _plan!.encode();
    // Serialize writes so rapid edits never restore an older snapshot.
    _pendingSave = _pendingSave.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (!await prefs.setString(key, snapshot)) {
          throw StateError('Не удалось сохранить план недели');
        }
      } catch (error) {
        if (mounted) _showError(error);
      }
    });
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('План не сохранён: $error')));
  }

  static PlannedIngredient _planned(RecipeIngredient row, int servings) =>
      PlannedIngredient(
        name: row.name,
        amount: row.amount,
        unit: row.unit,
        recipeServings: servings,
        weightGrams: row.weightGrams,
        caloriesPer100g: row.caloriesPer100g,
        proteinPer100g: row.proteinPer100g,
        fatPer100g: row.fatPer100g,
        carbsPer100g: row.carbsPer100g,
      );

  List<PlannedIngredient> _forRecipe(int id) => [
    for (final row in _ingredients[id] ?? <RecipeIngredient>[])
      _planned(row, _recipes[id]?.servings ?? 1),
  ];

  FamilyMealCompatibilityResult _compatibility(Recipe recipe) =>
      FamilyMealCompatibilityService.checkRecipe(
        recipe: recipe,
        members: _members,
        ingredients: _ingredients[recipe.id] ?? <RecipeIngredient>[],
      );

  FamilyMealCompatibilityResult _compatibilityForMeal(
    Recipe recipe,
    MealTime meal,
  ) => FamilyMealCompatibilityService.checkRecipe(
    recipe: recipe,
    members: [
      for (final member in _members)
        if (_mealSchedule!.enabled(member.id, meal)) member,
    ],
    ingredients: _ingredients[recipe.id] ?? <RecipeIngredient>[],
  );

  Map<int, double> _suggestedPortions(Recipe recipe, MealTime meal) {
    final share = switch (meal) {
      MealTime.breakfast => 0.25,
      MealTime.lunch => 0.30,
      MealTime.dinner => 0.30,
      MealTime.snack => 0.15,
    };
    return {
      for (final member in _members)
        member.id: _mealSchedule!.enabled(member.id, meal)
            ? _portionFor(member, recipe, meal, share)
            : 0,
    };
  }

  double _portionFor(
    FamilyMember member,
    Recipe recipe,
    MealTime meal,
    double share,
  ) {
    if (recipe.caloriesPerServing <= 0) return 1;
    try {
      final calories = NutritionCalculator.calculate(member).calories;
      final suggested =
          (calories * share / recipe.caloriesPerServing * 2).round() / 2;
      return suggested
          .clamp(0.5, _maximumPortionsForMember(member.id, meal, recipe.id))
          .toDouble();
    } catch (_) {
      return 1;
    }
  }

  WeeklyMealEntry? _entry(int day, MealTime meal) {
    for (final item in _plan!.entries) {
      if (item.day == day && item.meal == meal) return item;
    }
    return null;
  }

  void _replaceEntry(WeeklyMealEntry entry, {bool balanceDay = false}) {
    setState(() {
      _plan!.entries.removeWhere(
        (item) => item.day == entry.day && item.meal == entry.meal,
      );
      _plan!.entries.add(entry);
      if (balanceDay) {
        _clearDayAdditions(entry.day);
        _balanceDayInPlace(entry.day);
        _addDayExtras(entry.day);
      }
    });
    _save();
  }

  Map<int, Map<String, String>> _automaticMemberReplacements(
    FamilyMealCompatibilityResult result,
  ) {
    final replacements = <int, Map<String, String>>{};
    for (final person in result.members) {
      final member = _members.where((item) => item.id == person.memberId).first;
      for (final match in person.allergyIngredientMatches.entries) {
        final replacement = _safeAllergyReplacement(match.key, member);
        if (replacement != null) {
          (replacements[member.id] ??= {})[match.key] = replacement;
        }
      }
      for (final match in person.dislikedIngredientMatches.entries) {
        final candidates = IngredientSuggestions.alternatives[match.key];
        if (candidates == null) {
          continue;
        }
        final available = candidates.where((name) {
          return _ingredientNutrition.containsKey(
                WeeklyShoppingCalculator.normalize(name),
              ) &&
              !_conflictsWithMember(name, member);
        }).toList();
        final replacement = available.isEmpty ? null : available.first;
        if (replacement != null) {
          (replacements[member.id] ??= {})[match.key] = replacement;
        }
      }
    }
    return replacements;
  }

  String? _safeAllergyReplacement(String ingredient, FamilyMember member) {
    final normalized = WeeklyShoppingCalculator.normalize(ingredient);
    if (RegExp(r'петруш|укроп|кинз|базилик|зел[её]н.*лук')
        .hasMatch(normalized)) {
      return WeeklyMealEntry.omitIngredient;
    }
    final candidates = IngredientSuggestions.alternatives[ingredient];
    if (candidates == null) {
      return null;
    }
    for (final candidate in candidates) {
      if (_ingredientNutrition.containsKey(
            WeeklyShoppingCalculator.normalize(candidate),
          ) &&
          !_conflictsWithMember(candidate, member)) {
        return candidate;
      }
    }
    return null;
  }

  bool _applyAutomaticPlanReplacements({int startDay = 0}) {
    var changed = false;
    for (final entry in _plan!.entries.where((item) => item.day >= startDay)) {
      final recipe = _recipes[entry.recipeId];
      if (recipe == null) {
        continue;
      }
      final suggested = _automaticMemberReplacements(_compatibility(recipe));
      for (final person in suggested.entries) {
        final current = entry.memberReplacements[person.key];
        for (final replacement in person.value.entries) {
          if (current?.containsKey(replacement.key) ?? false) {
            continue;
          }
          if (entry.replacements.containsKey(replacement.key)) {
            continue;
          }
          (entry.memberReplacements[person.key] ??= {})[replacement.key] =
              replacement.value;
          changed = true;
        }
      }
    }
    return changed;
  }

  bool _clampLegacyPortions() {
    var changed = false;
    for (final entry in _plan!.entries) {
      for (final person in entry.portions.entries.toList()) {
        final maximum = _maximumPortionsForMember(
          person.key,
          entry.meal,
          entry.recipeId,
        );
        if (person.value > maximum) {
          entry.portions[person.key] = maximum;
          changed = true;
        }
      }
    }
    return changed;
  }

  double _caloriesPerPortion(
    WeeklyMealEntry entry,
    Recipe recipe,
    int memberId,
  ) {
    final onePortion = WeeklyMealEntry(
      day: entry.day,
      meal: entry.meal,
      recipeId: entry.recipeId,
      portions: {memberId: 1},
      replacements: {...entry.replacements},
      memberReplacements: _copyMemberReplacements(entry),
    );
    final nutrition = WeeklyShoppingCalculator.nutrition(
      entry: onePortion,
      ingredients: _forRecipe(recipe.id),
      replacements: _ingredientNutrition,
      memberId: memberId,
    );
    final calculated = nutrition?.calories;
    if (calculated != null && calculated.isFinite && calculated > 0) {
      return calculated;
    }
    return recipe.caloriesPerServing;
  }

  List<DailyMemberBalanceProfile> _dailyBalanceProfiles(int day) {
    final entries = {
      for (final entry in _plan!.entries.where((entry) => entry.day == day))
        entry.meal: entry,
    };
    final profiles = <DailyMemberBalanceProfile>[];
    for (final member in _members) {
      final requiredMeals = MealTime.values
          .where((meal) => _mealSchedule!.enabled(member.id, meal))
          .toList();
      if (requiredMeals.isEmpty ||
          requiredMeals.any((meal) => !entries.containsKey(meal))) {
        continue;
      }
      try {
        final calories = <MealTime, double>{};
        for (final meal in requiredMeals) {
          final entry = entries[meal]!;
          final recipe = _recipes[entry.recipeId];
          if (recipe == null) {
            calories.clear();
            break;
          }
          final value = _caloriesPerPortion(entry, recipe, member.id);
          if (!value.isFinite || value <= 0) {
            calories.clear();
            break;
          }
          calories[meal] = value;
        }
        if (calories.length == requiredMeals.length) {
          profiles.add(
            DailyMemberBalanceProfile(
              memberId: member.id,
              targetCalories: NutritionCalculator.calculate(member).calories,
              caloriesPerPortion: calories,
            ),
          );
        }
      } catch (_) {
        // A profile without a calorie target is left unchanged.
      }
    }
    return profiles;
  }

  void _balanceDayInPlace(int day) {
    final entries = {
      for (final entry in _plan!.entries.where((entry) => entry.day == day))
        entry.meal: entry,
    };
    for (final member in _members) {
      if (!MealTime.values.any(
        (meal) => _mealSchedule!.enabled(member.id, meal),
      )) {
        for (final entry in entries.values) {
          entry.portions[member.id] = 0;
        }
      }
    }
    for (final profile in _dailyBalanceProfiles(day)) {
      final balanced = DailyMenuBalancer.balance(
        targetCalories: profile.targetCalories,
        meals: [
          for (final meal in profile.caloriesPerPortion.entries)
            DailyMealBalanceInput(
              meal: meal.key,
              caloriesPerPortion: meal.value,
            ),
        ],
        maximumPortionsByMeal: {
          for (final meal in profile.caloriesPerPortion.keys)
            meal: _maximumPortionsForMember(
              profile.memberId,
              meal,
              entries[meal]?.recipeId,
            ),
        },
      );
      for (final entry in entries.values) {
        entry.portions[profile.memberId] = balanced.portions[entry.meal] ?? 0;
      }
    }
  }

  double _maximumPortionsForMember(int memberId, MealTime meal, int? recipeId) {
    final enabledMeals = MealTime.values
        .where((item) => _mealSchedule!.enabled(memberId, item))
        .length;
    var maximum = DailyMenuBalancer.maximumPortionsForSchedule(
      meal,
      enabledMeals: enabledMeals,
    );
    if (recipeId == null ||
        (meal != MealTime.lunch && meal != MealTime.dinner)) {
      return maximum;
    }
    final recipe = _recipes[recipeId];
    if (recipe == null || recipe.servings <= 0) {
      return maximum;
    }
    for (final ingredient
        in _ingredients[recipeId] ?? const <RecipeIngredient>[]) {
      if (SmartWeeklyMenuSelector.primaryProteinGroup(ingredient.name) ==
          null) {
        continue;
      }
      final weight = ingredient.weightGrams;
      if (weight == null || !weight.isFinite || weight <= 0) {
        continue;
      }
      final candidate = DailyMenuBalancer.maximumPortionsForProteinWeight(
        scheduleMaximum: maximum,
        proteinGramsPerPortion: weight / recipe.servings,
      );
      if (candidate < maximum) {
        maximum = candidate;
      }
    }
    return maximum;
  }

  void _clearDayAdditions(int day) {
    for (final entry in _plan!.entries.where((item) => item.day == day)) {
      entry.memberAdditions.clear();
    }
  }

  void _addDayExtras(int day) {
    final entries = _plan!.entries.where((entry) => entry.day == day).toList();
    for (final member in _members) {
      double target;
      try {
        target = NutritionCalculator.calculate(member).calories;
      } catch (_) {
        continue;
      }
      var actual = _memberDayCalories(day, member.id) ?? 0;
      final enabledMeals = MealTime.values
          .where((meal) => _mealSchedule!.enabled(member.id, meal))
          .length;
      final used = <String>{};
      final additionsByMeal = <MealTime, int>{};
      final mealsWithStarch = <MealTime>{};
      for (final entry in entries) {
        // Ingredients from meals this person skips must not block a useful
        // personal side at lunch or dinner.
        if ((entry.portions[member.id] ?? 0) > 0 &&
            _mealSchedule!.enabled(member.id, entry.meal)) {
          for (final ingredient
              in _ingredients[entry.recipeId] ?? const <RecipeIngredient>[]) {
            used.add(WeeklyShoppingCalculator.normalize(ingredient.name));
          }
        }
        for (final addition
            in entry.memberAdditions[member.id] ??
                const <PersonalMealAddition>[]) {
          final key = WeeklyShoppingCalculator.normalize(addition.name);
          used.add(key);
          additionsByMeal.update(
            entry.meal,
            (count) => count + 1,
            ifAbsent: () => 1,
          );
          if (SmartWeeklyMenuSelector.isStarchAddition(addition.name)) {
            mealsWithStarch.add(entry.meal);
          }
        }
      }
      for (var attempt = 0; attempt < 12; attempt++) {
        final missing = target - actual;
        if (missing <= target * 0.05) {
          break;
        }
        ({
          WeeklyMealEntry entry,
          PlannedIngredient product,
          double grams,
          double calories,
        })?
        best;
        var bestScore = double.infinity;
        for (final entry in entries) {
          if (entry.meal == MealTime.snack ||
              (entry.portions[member.id] ?? 0) <= 0 ||
              !_mealSchedule!.enabled(member.id, entry.meal)) {
            continue;
          }
          final additionsInMeal = additionsByMeal[entry.meal] ?? 0;
          if (additionsInMeal >=
              SmartWeeklyMenuSelector.maximumPersonalAdditions(
                entry.meal,
                enabledMeals: enabledMeals,
              )) {
            continue;
          }
          for (final suggestion in _extraSuggestions(
            entry.meal,
            enabledMeals: enabledMeals,
          )) {
            final key = WeeklyShoppingCalculator.normalize(suggestion.name);
            final recipeIngredientNames =
                (_ingredients[entry.recipeId] ?? const <RecipeIngredient>[])
                    .map(
                      (ingredient) =>
                          WeeklyShoppingCalculator.normalize(ingredient.name),
                    )
                    .toSet();
            if (used.contains(key) ||
                recipeIngredientNames.contains(key) ||
                _weeklyAdditionUseCount(member.id, key) >=
                    SmartWeeklyMenuSelector.maximumWeeklyAdditionUses ||
                _conflictsWithMember(suggestion.name, member)) {
              continue;
            }
            final isStarch = SmartWeeklyMenuSelector.isStarchAddition(
              suggestion.name,
            );
            if (isStarch && mealsWithStarch.contains(entry.meal)) {
              continue;
            }
            final product = _ingredientNutrition[key];
            final caloriesPer100g = product?.caloriesPer100g;
            if (product == null ||
                caloriesPer100g == null ||
                caloriesPer100g <= 0 ||
                product.proteinPer100g == null ||
                product.fatPer100g == null ||
                product.carbsPer100g == null) {
              continue;
            }
            if (!SmartWeeklyMenuSelector.isAdditionAllowedForDiet(
              productName: suggestion.name,
              carbsPer100g: product.carbsPer100g!,
              dietType: member.dietType,
            )) {
              continue;
            }
            final grams = suggestion.grams;
            final calories = caloriesPer100g * grams / 100;
            // An addition should move the day closer to the target, not turn
            // a small deficit into a larger surplus.
            if ((missing - calories).abs() + 0.001 >= missing.abs()) {
              continue;
            }
            final score = SmartWeeklyMenuSelector.additionScore(
              remainingCalories: missing,
              candidateCalories: calories,
              targetCalories: target,
              additionsAlreadyInMeal: additionsInMeal,
              weeklyUseCount: _weeklyAdditionUseCount(member.id, key),
            );
            if (score + 0.001 < bestScore) {
              bestScore = score;
              best = (
                entry: entry,
                product: product,
                grams: grams,
                calories: calories,
              );
            }
          }
        }
        if (best == null) {
          break;
        }
        final selected = best;
        (selected.entry.memberAdditions[member.id] ??= []).add(
          PersonalMealAddition(
            name: selected.product.name,
            grams: selected.grams,
          ),
        );
        final key = WeeklyShoppingCalculator.normalize(selected.product.name);
        used.add(key);
        additionsByMeal.update(
          selected.entry.meal,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
        if (SmartWeeklyMenuSelector.isStarchAddition(selected.product.name)) {
          mealsWithStarch.add(selected.entry.meal);
        }
        actual += selected.calories;
      }
    }
  }

  int _weeklyAdditionUseCount(int memberId, String normalizedName) {
    var count = 0;
    for (final entry in _plan!.entries) {
      for (final addition
          in entry.memberAdditions[memberId] ??
              const <PersonalMealAddition>[]) {
        if (WeeklyShoppingCalculator.normalize(addition.name) ==
            normalizedName) {
          count++;
        }
      }
    }
    return count;
  }

  List<({String name, double grams})> _extraSuggestions(
    MealTime meal, {
    required int enabledMeals,
  }) => switch (meal) {
    MealTime.breakfast => const [
      (name: 'Миндаль', grams: 30),
      (name: 'Авокадо', grams: 100),
      (name: 'Сыр чеддер', grams: 40),
      (name: 'Натуральный йогурт', grams: 200),
      (name: 'Творог', grams: 200),
      (name: 'Банан', grams: 120),
      (name: 'Яблоко', grams: 150),
    ],
    MealTime.snack => const [
      (name: 'Миндаль', grams: 30),
      (name: 'Натуральный йогурт', grams: 200),
      (name: 'Творог', grams: 150),
      (name: 'Яблоко', grams: 150),
      (name: 'Банан', grams: 120),
      (name: 'Сыр чеддер', grams: 40),
      (name: 'Авокадо', grams: 100),
    ],
    MealTime.lunch || MealTime.dinner when enabledMeals <= 2 => const [
      (name: 'Рис сухой', grams: 100),
      (name: 'Гречка сухая', grams: 100),
      (name: 'Паста сухая', grams: 100),
      (name: 'Картофель', grams: 350),
      (name: 'Авокадо', grams: 150),
      (name: 'Миндаль', grams: 60),
      (name: 'Сыр чеддер', grams: 60),
      (name: 'Натуральный йогурт', grams: 300),
      (name: 'Творог', grams: 250),
      (name: 'Сливочное масло', grams: 25),
      (name: 'Яйцо', grams: 100),
    ],
    MealTime.lunch || MealTime.dinner => const [
      (name: 'Рис сухой', grams: 70),
      (name: 'Гречка сухая', grams: 70),
      (name: 'Паста сухая', grams: 80),
      (name: 'Картофель', grams: 250),
      (name: 'Авокадо', grams: 100),
      (name: 'Миндаль', grams: 30),
      (name: 'Сыр чеддер', grams: 40),
      (name: 'Натуральный йогурт', grams: 200),
      (name: 'Творог', grams: 150),
      (name: 'Сливочное масло', grams: 15),
      (name: 'Яйцо', grams: 50),
    ],
  };

  List<DailyMealReplacementOption> _dayReplacementOptions(
    int day,
    List<DailyMemberBalanceProfile> profiles,
  ) {
    final options = <DailyMealReplacementOption>[];
    final entries = _plan!.entries.where((entry) => entry.day == day).toList();
    for (final entry in entries) {
      // Do not discard a replacement that the family selected manually.
      final originalRecipe = _recipes[entry.recipeId];
      if (originalRecipe == null ||
          entry.replacements.isNotEmpty ||
          !_hasOnlyAutomaticReplacements(entry, originalRecipe)) {
        continue;
      }
      final desired = [
        for (final profile in profiles)
          if (profile.caloriesPerPortion.containsKey(entry.meal))
            profile.targetCalories * DailyMenuBalancer.mealWeight(entry.meal),
      ];
      if (desired.isEmpty) {
        continue;
      }
      final compatible = _recipes.values.where((recipe) {
        return recipe.id != entry.recipeId &&
            !entries.any(
              (other) =>
                  other.meal != entry.meal && other.recipeId == recipe.id,
            ) &&
            _fitsMeal(recipe, entry.meal) &&
            _compatibilityForMeal(recipe, entry.meal).level ==
                MealCompatibilityLevel.compatible;
      }).toList();
      compatible.sort((left, right) {
        double distance(Recipe recipe) => desired
            .map((value) => (recipe.caloriesPerServing - value).abs())
            .reduce((first, second) => first < second ? first : second);
        final comparison = distance(left).compareTo(distance(right));
        return comparison != 0 ? comparison : left.id.compareTo(right.id);
      });
      // Evaluating every recipe would make the web interface pause. Recipes
      // nearest the expected meal calories plus both extremes cover the useful
      // choices while keeping the button responsive.
      final shortlist = <int, Recipe>{};
      for (final recipe in compatible.take(18)) {
        shortlist[recipe.id] = recipe;
      }
      final byCalories = [...compatible]
        ..sort(
          (left, right) =>
              left.caloriesPerServing.compareTo(right.caloriesPerServing),
        );
      for (final recipe in byCalories.take(3)) {
        shortlist[recipe.id] = recipe;
      }
      for (final recipe in byCalories.reversed.take(3)) {
        shortlist[recipe.id] = recipe;
      }
      for (final recipe in shortlist.values) {
        final compatibility = _compatibility(recipe);
        final candidate = WeeklyMealEntry(
          day: day,
          meal: entry.meal,
          recipeId: recipe.id,
          portions: {for (final profile in profiles) profile.memberId: 1},
          memberReplacements: _automaticMemberReplacements(compatibility),
        );
        final caloriesByMember = <int, double>{};
        for (final profile in profiles) {
          if (!profile.caloriesPerPortion.containsKey(entry.meal)) {
            continue;
          }
          caloriesByMember[profile.memberId] = _caloriesPerPortion(
            candidate,
            recipe,
            profile.memberId,
          );
        }
        options.add(
          DailyMealReplacementOption(
            meal: entry.meal,
            recipeId: recipe.id,
            caloriesPerPortionByMember: caloriesByMember,
          ),
        );
      }
    }
    return options;
  }

  bool _hasOnlyAutomaticReplacements(WeeklyMealEntry entry, Recipe recipe) {
    final automatic = _automaticMemberReplacements(_compatibility(recipe));
    for (final person in entry.memberReplacements.entries) {
      for (final replacement in person.value.entries) {
        if (automatic[person.key]?[replacement.key] != replacement.value) {
          return false;
        }
      }
    }
    return true;
  }

  double _dayPlanScore(int day) {
    var score = 0.0;
    for (final member in _members) {
      try {
        final target = NutritionCalculator.calculate(member).calories;
        final actual = _memberDayCalories(day, member.id);
        if (target > 0 && actual != null) {
          final difference = (actual - target).abs() / target;
          score += difference * difference;
        }
      } catch (_) {
        // Profiles without a calorie target cannot be scored.
      }
    }
    final ids = _plan!.entries
        .where((entry) => entry.day == day)
        .map((entry) => entry.recipeId)
        .toList();
    score += (ids.length - ids.toSet().length) * 0.1;
    return score;
  }

  void _recalculateDay(int day) {
    _clearDayAdditions(day);
    _balanceDayInPlace(day);
    _addDayExtras(day);
  }

  List<String> _improveDayWithRecipeReplacement(int day) {
    final changed = <String>[];
    // Compare the complete day, including personal additions. A recipe
    // with more calories on paper may leave another member worse off.
    for (var change = 0; change < 2; change++) {
      final profiles = _dailyBalanceProfiles(day);
      final options = _dayReplacementOptions(day, profiles);
      if (options.isEmpty) break;
      final original = _plan!.entries
          .where((entry) => entry.day == day)
          .map((entry) => WeeklyMealEntry.fromJson(entry.toJson()))
          .toList();
      final originalScore = _dayPlanScore(day);
      var bestScore = originalScore;
      DailyMealReplacementOption? best;
      for (final option in options) {
        final current = _entry(day, option.meal);
        final recipe = _recipes[option.recipeId];
        if (current == null || recipe == null) continue;
        _plan!.entries.remove(current);
        _plan!.entries.add(
          WeeklyMealEntry(
            day: day,
            meal: current.meal,
            recipeId: recipe.id,
            portions: {...current.portions},
            memberReplacements: _automaticMemberReplacements(
              _compatibility(recipe),
            ),
          ),
        );
        _recalculateDay(day);
        final score = _dayPlanScore(day);
        if (score + 0.002 < bestScore) {
          bestScore = score;
          best = option;
        }
        _plan!.entries
          ..removeWhere((entry) => entry.day == day)
          ..addAll(
            original.map((entry) => WeeklyMealEntry.fromJson(entry.toJson())),
          );
      }
      if (best == null) break;
      final previous = _entry(day, best.meal)!;
      final replacement = _recipes[best.recipeId]!;
      final oldName = _recipes[previous.recipeId]!.name;
      _plan!.entries.remove(previous);
      _plan!.entries.add(
        WeeklyMealEntry(
          day: day,
          meal: best.meal,
          recipeId: replacement.id,
          portions: {...previous.portions},
          memberReplacements: _automaticMemberReplacements(
            _compatibility(replacement),
          ),
        ),
      );
      _recalculateDay(day);
      changed.add('${best.meal.title}: $oldName → ${replacement.name}');
    }
    return changed;
  }

  List<String> _remainingDayDeficits(int day) {
    final remaining = <String>[];
    for (final member in _members) {
      try {
        final target = NutritionCalculator.calculate(member).calories;
        final actual = _memberDayCalories(day, member.id);
        if (actual != null && actual < target * 0.9) {
          remaining.add(
            '${member.name}: не хватает '
            '${(target - actual).round()} ккал',
          );
        }
      } catch (_) {
        // Incomplete profiles are displayed without a calorie estimate.
      }
    }
    return remaining;
  }

  void _balanceDayWithRecipeReplacement(int day) {
    var message = 'Основные блюда и персональные дополнения пересчитаны.';
    setState(() {
      final changed = <String>[];
      final missingMeals = <String>[];
      final candidatesByMeal = _autoCandidatesByMeal();
      final usage = <int, int>{};
      for (final entry in _plan!.entries) {
        usage.update(entry.recipeId, (count) => count + 1, ifAbsent: () => 1);
      }
      for (final meal in MealTime.dailyOrder) {
        final candidates = candidatesByMeal[meal];
        if (candidates == null || _entry(day, meal) != null) continue;
        if (candidates.isEmpty) {
          missingMeals.add(meal.title);
          continue;
        }
        final selected = SmartWeeklyMenuSelector.choose(
          meal: meal,
          candidates: SmartWeeklyMenuSelector.preferWithinWeeklyLimit(
            candidates,
            usage,
          ),
          usage: usage,
          previousRecipeId: _entry(day - 1, meal)?.recipeId,
        );
        final recipe = _recipes[selected.id]!;
        _plan!.entries.add(
          WeeklyMealEntry(
            day: day,
            meal: meal,
            recipeId: recipe.id,
            portions: _suggestedPortions(recipe, meal),
          ),
        );
        usage.update(recipe.id, (count) => count + 1, ifAbsent: () => 1);
        changed.add('${meal.title}: ${recipe.name}');
      }
      _recalculateDay(day);
      changed.addAll(_improveDayWithRecipeReplacement(day));
      final remaining = _remainingDayDeficits(day);
      if (changed.isNotEmpty) message += ' ${changed.join('; ')}.';
      if (missingMeals.isNotEmpty) {
        message += ' Нет подходящих вариантов: ${missingMeals.join(', ')}.';
      }
      if (remaining.isNotEmpty) {
        message += ' Остался дефицит: ${remaining.join('; ')}.';
      }
    });
    _save();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _choose(int day, MealTime meal) async {
    final query = TextEditingController();
    final compatibility = {
      for (final recipe in _recipes.values)
        recipe.id: meal == MealTime.snack
            ? _compatibilityForMeal(recipe, meal)
            : _compatibility(recipe),
    };
    final usage = <int, int>{};
    for (final entry in _plan!.entries) {
      if (entry.day == day && entry.meal == meal) {
        continue;
      }
      usage.update(entry.recipeId, (count) => count + 1, ifAbsent: () => 1);
    }
    final candidates = [
      for (final recipe in _recipes.values)
        AutoRecipeCandidate(
          id: recipe.id,
          name: recipe.name,
          prepMinutes: recipe.prepMinutes,
          likedMatches: compatibility[recipe.id]!.members.fold(
            0,
            (sum, member) => sum + member.likedMatches.length,
          ),
        ),
    ];
    final ranked = SmartWeeklyMenuSelector.rank(
      meal: meal,
      candidates: candidates,
      usage: usage,
      previousRecipeId: day == 0 ? null : _entry(day - 1, meal)?.recipeId,
    );
    final rankById = {
      for (var index = 0; index < ranked.length; index++)
        ranked[index].id: index,
    };
    final candidateById = {for (final item in candidates) item.id: item};
    final selected = await showDialog<Recipe>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          final options =
              _recipes.values.where((recipe) {
                final isLightSnack = LightSnackCatalog.contains(recipe.id);
                if (isLightSnack != (meal == MealTime.snack)) return false;
                if (isLightSnack &&
                    compatibility[recipe.id]!.level !=
                        MealCompatibilityLevel.compatible) {
                  return false;
                }
                final search = query.text.trim().toLowerCase();
                final localizedName = AppTranslations.instance
                    .translate(recipe.name, Localizations.localeOf(context))
                    .toLowerCase();
                return recipe.name.toLowerCase().contains(search) ||
                    localizedName.contains(search);
              }).toList()..sort((left, right) {
                final leftLevel = compatibility[left.id]!.level.index;
                final rightLevel = compatibility[right.id]!.level.index;
                final levelCompare = leftLevel.compareTo(rightLevel);
                if (levelCompare != 0) {
                  return levelCompare;
                }
                return rankById[left.id]!.compareTo(rankById[right.id]!);
              });
          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 24,
            ),
            title: Text('${meal.title}: выбрать рецепт'),
            content: SizedBox(
              width: double.maxFinite,
              height: MediaQuery.sizeOf(context).height < 720 ? 340 : 440,
              child: Column(
                children: [
                  TextField(
                    controller: query,
                    onChanged: (_) => refresh(() {}),
                    decoration: InputDecoration(
                      labelText: context.tr('Поиск рецепта'),
                      prefixIcon: const Icon(Icons.search),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final recipe = options[index];
                        final result = compatibility[recipe.id]!;
                        final candidate = candidateById[recipe.id]!;
                        final blocked =
                            result.level == MealCompatibilityLevel.incompatible;
                        final reasons = <String>[
                          if (result.level == MealCompatibilityLevel.compatible)
                            'Подходит всей семье'
                          else if (!blocked)
                            'Можно адаптировать',
                          if (candidate.likedMatches > 0)
                            'Любимые продукты: ${candidate.likedMatches}',
                          if ((usage[recipe.id] ?? 0) == 0)
                            'Без повтора на этой неделе',
                          if (_fitsMeal(recipe, meal))
                            'Подходит для ${meal.title.toLowerCase()}',
                        ];
                        return ListTile(
                          title: Text(recipe.name),
                          subtitle: Text(
                            blocked
                                ? 'Есть противопоказание или аллергия — рецепт недоступен'
                                : '${reasons.take(3).join(' · ')}\n'
                                      '${recipe.prepMinutes ?? '?'} мин · '
                                      '${recipe.caloriesPerServing.round()} ккал на стандартную тарелку',
                          ),
                          isThreeLine: !blocked,
                          trailing: index == 0 && !blocked
                              ? const Chip(label: Text('Рекомендуем'))
                              : null,
                          enabled: !blocked,
                          onTap: blocked
                              ? null
                              : () => Navigator.pop(context, recipe),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Отмена'),
              ),
            ],
          );
        },
      ),
    );
    query.dispose();
    if (selected == null || !mounted) return;
    _replaceEntry(
      WeeklyMealEntry(
        day: day,
        meal: meal,
        recipeId: selected.id,
        portions: _suggestedPortions(selected, meal),
        memberReplacements: _automaticMemberReplacements(
          compatibility[selected.id]!,
        ),
      ),
      balanceDay: true,
    );
  }

  bool _fitsMeal(Recipe recipe, MealTime meal) {
    if (meal == MealTime.snack || LightSnackCatalog.contains(recipe.id)) {
      return meal == MealTime.snack && LightSnackCatalog.contains(recipe.id);
    }
    return SmartWeeklyMenuSelector.isSuitableForMeal(recipe.name, meal);
  }

  Map<MealTime, List<AutoRecipeCandidate>> _autoCandidatesByMeal() {
    final candidatesByMeal = <MealTime, List<AutoRecipeCandidate>>{};
    for (final meal in MealTime.dailyOrder) {
      if (!_mealSchedule!.anyoneEnabled(
        _members.map((member) => member.id),
        meal,
      )) {
        continue;
      }
      final candidates = <AutoRecipeCandidate>[];
      for (final recipe in _recipes.values) {
        final result = _compatibilityForMeal(recipe, meal);
        if (result.level != MealCompatibilityLevel.compatible ||
            !_fitsMeal(recipe, meal)) {
          continue;
        }
        candidates.add(
          AutoRecipeCandidate(
            id: recipe.id,
            name: recipe.name,
            prepMinutes: recipe.prepMinutes,
            likedMatches: result.members.fold(
              0,
              (sum, member) => sum + member.likedMatches.length,
            ),
          ),
        );
      }
      candidatesByMeal[meal] = candidates;
    }
    return candidatesByMeal;
  }

  bool _rebuildAutoPlan({required int startDay}) {
    final candidatesByMeal = _autoCandidatesByMeal();
    if (candidatesByMeal.values.every((candidates) => candidates.isEmpty)) {
      _showError(
        'Нет рецептов, подходящих всей семье. Выберите вручную с адаптацией.',
      );
      return false;
    }
    final daysWithDeficit = <String>[];
    setState(() {
      _plan!.entries.removeWhere((entry) => entry.day >= startDay);
      final usage = <int, int>{};
      final proteinUsage = <String, int>{};
      final previousByMeal = <MealTime, int>{};
      final preserved = _plan!.entries.toList()
        ..sort((left, right) {
          final dayCompare = left.day.compareTo(right.day);
          return dayCompare != 0
              ? dayCompare
              : left.meal.index.compareTo(right.meal.index);
        });
      for (final entry in preserved) {
        usage.update(entry.recipeId, (count) => count + 1, ifAbsent: () => 1);
        previousByMeal[entry.meal] = entry.recipeId;
        if (entry.meal == MealTime.lunch || entry.meal == MealTime.dinner) {
          final recipe = _recipes[entry.recipeId];
          final group = recipe == null
              ? null
              : SmartWeeklyMenuSelector.primaryProteinGroup(recipe.name);
          if (group != null) {
            proteinUsage.update(group, (count) => count + 1, ifAbsent: () => 1);
          }
        }
      }

      for (var day = startDay; day < 7; day++) {
        final dayProteinGroups = <String>{};
        for (final meal in MealTime.dailyOrder) {
          if (!_mealSchedule!.anyoneEnabled(
            _members.map((member) => member.id),
            meal,
          )) {
            continue;
          }
          final mealCandidates =
              candidatesByMeal[meal] ?? const <AutoRecipeCandidate>[];
          if (mealCandidates.isEmpty) continue;
          final withinWeeklyLimit = SmartWeeklyMenuSelector.preferWithinWeeklyLimit(
            mealCandidates,
            usage,
          );
          final withinProteinLimit =
              meal == MealTime.lunch || meal == MealTime.dinner
              ? withinWeeklyLimit
                    .where(
                      (candidate) =>
                          SmartWeeklyMenuSelector.belowWeeklyPrimaryProteinLimit(
                            candidate.name,
                            proteinUsage,
                          ),
                    )
                    .toList()
              : withinWeeklyLimit;
          final varietyCandidates = withinProteinLimit.isEmpty
              ? withinWeeklyLimit
              : withinProteinLimit;
          final dailyProteinCandidates =
              SmartWeeklyMenuSelector.preferUnusedDailyProtein(
                varietyCandidates,
                dayProteinGroups,
              );
          final unusedToday = dailyProteinCandidates
              .where(
                (candidate) => !_plan!.entries.any(
                  (entry) => entry.day == day && entry.recipeId == candidate.id,
                ),
              )
              .toList();
          final selected = SmartWeeklyMenuSelector.choose(
            meal: meal,
            candidates: unusedToday.isEmpty
                ? dailyProteinCandidates
                : unusedToday,
            usage: usage,
            proteinUsage: proteinUsage,
            previousRecipeId: previousByMeal[meal],
          );
          final recipe = _recipes[selected.id]!;
          _plan!.entries.add(
            WeeklyMealEntry(
              day: day,
              meal: meal,
              recipeId: recipe.id,
              portions: _suggestedPortions(recipe, meal),
            ),
          );
          usage.update(recipe.id, (count) => count + 1, ifAbsent: () => 1);
          dayProteinGroups.addAll(
            SmartWeeklyMenuSelector.proteinGroups(recipe.name),
          );
          if (meal == MealTime.lunch || meal == MealTime.dinner) {
            final group = SmartWeeklyMenuSelector.primaryProteinGroup(
              recipe.name,
            );
            if (group != null) {
              proteinUsage.update(
                group,
                (count) => count + 1,
                ifAbsent: () => 1,
              );
            }
          }
          previousByMeal[meal] = recipe.id;
        }
        _balanceDayInPlace(day);
        _addDayExtras(day);
      }
      for (var day = startDay; day < 7; day++) {
        _improveDayWithRecipeReplacement(day);
        if (_remainingDayDeficits(day).isNotEmpty) {
          daysWithDeficit.add(_weekday(day));
        }
      }
    });
    final missingMeals = candidatesByMeal.entries
        .where((entry) => entry.value.isEmpty)
        .map((entry) => entry.key.title)
        .toList();
    final messages = [
      if (missingMeals.isNotEmpty)
        'Нет подходящих вариантов: ${missingMeals.join(', ')}.',
      if (daysWithDeficit.isNotEmpty)
        'Остался дефицит калорий: ${daysWithDeficit.join(', ')}.',
    ];
    if (messages.isNotEmpty) {
      _showError(messages.join(' '));
    }
    return true;
  }

  int _firstEditableDay() {
    final today = DateUtils.dateOnly(DateTime.now());
    final sunday = DateUtils.dateOnly(_weekStart);
    final saturday = DateUtils.addDaysToDate(sunday, 6);
    if (today.isBefore(sunday)) return 0;
    if (today.isAfter(saturday)) return 7;
    return today.weekday % 7;
  }

  Future<void> _markProfileChangesApplied() async {
    final pending = _profileChanges;
    if (pending == null) return;
    await _profileChangeTracker.markWeekApplied(
      familyId: widget.familyId,
      monday: _weekStart,
      revision: pending.revision,
    );
    if (mounted) setState(() => _profileChanges = null);
  }

  Future<void> _reviewProfileChanges() async {
    final pending = _profileChanges;
    if (pending == null) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Обновить меню по новым данным?'),
        content: Text(
          pending.affectsPreferences
              ? 'Изменились предпочтения или ограничения. Рекомендуется '
                    'пересобрать блюда на сегодня и последующие дни. '
                    'Прошедшие дни сохранятся.'
              : 'Изменились вес, цель или активность. Можно сохранить блюда '
                    'и пересчитать только личные порции на сегодня и '
                    'последующие дни.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Позже'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, 'portions'),
            child: const Text('Только порции'),
          ),
          if (pending.affectsPreferences)
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, 'rebuild'),
              child: const Text('Пересобрать блюда'),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final members = await _database.getFamilyMembers(widget.familyId);
    if (!mounted) return;
    final startDay = _firstEditableDay();
    if (startDay >= 7) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Прошедшая неделя не изменяется')),
      );
      await _markProfileChangesApplied();
      return;
    }
    setState(() => _members = members);
    if (choice == 'rebuild') {
      if (!_rebuildAutoPlan(startDay: startDay)) return;
    } else {
      setState(() {
        for (var day = startDay; day < 7; day++) {
          _clearDayAdditions(day);
          _balanceDayInPlace(day);
          _addDayExtras(day);
        }
        _applyAutomaticPlanReplacements(startDay: startDay);
      });
    }
    _save();
    await _pendingSave;
    await _markProfileChangesApplied();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Меню обновлено по новым данным')),
      );
    }
  }

  Future<void> _fillWeek() async {
    if (_members.isEmpty) {
      _showError('Сначала добавьте членов семьи');
      return;
    }
    if (_plan!.entries.isNotEmpty) {
      final rebuild = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Пересобрать меню на неделю?'),
          content: const Text(
            'Текущие блюда и ручные изменения этой недели будут заменены. '
            'Настройки приёмов пищи, ограничения и предпочтения сохранятся.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Пересобрать'),
            ),
          ],
        ),
      );
      if (rebuild != true || !mounted) return;
    }
    if (!_rebuildAutoPlan(startDay: 0)) return;
    _save();
    await _pendingSave;
    await _markProfileChangesApplied();
  }

  Future<void> _configureMeals() async {
    final edited = {
      for (final member in _members)
        member.id: {...?_mealSchedule!.mealsByMember[member.id]},
    };
    final result = await showDialog<Map<int, Set<MealTime>>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          title: const Text('Кто какие приёмы пищи ест'),
          content: SizedBox(
            width: double.maxFinite,
            height: MediaQuery.sizeOf(context).height < 720 ? 350 : 460,
            child: ListView(
              children: [
                const Text(
                  'Настройка действует для автоматического меню. '
                  'Например, если человек не завтракает, утром для него '
                  'еда рассчитываться не будет.',
                ),
                const SizedBox(height: 12),
                for (final member in _members) ...[
                  Text(
                    member.name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  for (final meal in MealTime.dailyOrder)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(meal.title),
                      value: edited[member.id]!.contains(meal),
                      onChanged: (selected) => refresh(() {
                        if (selected ?? false) {
                          edited[member.id]!.add(meal);
                        } else {
                          edited[member.id]!.remove(meal);
                        }
                      }),
                    ),
                  const Divider(),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, edited),
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) {
      return;
    }
    final previous = _mealSchedule!;
    final schedule = WeeklyMealSchedule(result);
    final updated = <WeeklyMealEntry>[];
    for (final entry in _plan!.entries) {
      final portions = {...entry.portions};
      final recipe = _recipes[entry.recipeId];
      for (final member in _members) {
        final wasEnabled = previous.enabled(member.id, entry.meal);
        final isEnabled = schedule.enabled(member.id, entry.meal);
        if (!isEnabled) {
          portions[member.id] = 0;
        } else if (!wasEnabled &&
            (portions[member.id] ?? 0) == 0 &&
            recipe != null) {
          final share = switch (entry.meal) {
            MealTime.breakfast => 0.25,
            MealTime.lunch => 0.30,
            MealTime.dinner => 0.30,
            MealTime.snack => 0.15,
          };
          portions[member.id] = _portionFor(member, recipe, entry.meal, share);
        }
      }
      updated.add(
        WeeklyMealEntry(
          day: entry.day,
          meal: entry.meal,
          recipeId: entry.recipeId,
          portions: portions,
          replacements: {...entry.replacements},
          memberReplacements: _copyMemberReplacements(entry),
          memberAdditions: _copyMemberAdditions(entry),
        ),
      );
    }
    setState(() {
      _mealSchedule = schedule;
      _plan!.entries
        ..clear()
        ..addAll(updated);
      for (var day = 0; day < 7; day++) {
        _clearDayAdditions(day);
        _balanceDayInPlace(day);
        _addDayExtras(day);
      }
    });
    await _saveSchedule();
    _save();
  }

  String _quantity(double amount) {
    if (amount == amount.roundToDouble()) {
      return amount.toStringAsFixed(0);
    }
    if (amount * 10 == (amount * 10).roundToDouble()) {
      return amount.toStringAsFixed(1);
    }
    return amount.toStringAsFixed(2);
  }

  Map<int, Map<String, String>> _copyMemberReplacements(
    WeeklyMealEntry entry,
  ) => {
    for (final person in entry.memberReplacements.entries)
      person.key: {...person.value},
  };

  Map<int, List<PersonalMealAddition>> _copyMemberAdditions(
    WeeklyMealEntry entry,
  ) => {
    for (final person in entry.memberAdditions.entries)
      person.key: [...person.value],
  };

  String _memberNutritionLabel(
    WeeklyMealEntry entry,
    Recipe recipe,
    int memberId,
  ) {
    final value = WeeklyShoppingCalculator.nutrition(
      entry: entry,
      ingredients: _forRecipe(recipe.id),
      replacements: _ingredientNutrition,
      memberId: memberId,
    );
    if (value == null) {
      return '';
    }
    return ' · ${value.calories.round()} ккал · '
        'Б ${value.protein.round()} · Ж ${value.fat.round()} · '
        'У ${value.carbs.round()} г';
  }

  String _memberIngredientAmounts(
    WeeklyMealEntry entry,
    Recipe recipe,
    int memberId,
  ) {
    final locale = Localizations.localeOf(context);
    final translations = AppTranslations.instance;
    final servingMultiplier = (entry.portions[memberId] ?? 0) / recipe.servings;
    if (servingMultiplier <= 0) {
      return '';
    }
    final values = <String>[];
    for (final ingredient in _ingredients[recipe.id] ?? <RecipeIngredient>[]) {
      if (entry.omittedFor(memberId, ingredient.name)) {
        continue;
      }
      final replacement = entry.replacementFor(memberId, ingredient.name);
      final name = replacement ?? ingredient.name;
      final localizedName = translations.localizedFoodName(
        name: name,
        locale: locale,
      );
      final quantity = IngredientQuantityFormatter.format(
        name: name,
        amount: ingredient.amount,
        unit: ingredient.unit,
        weightGrams: ingredient.weightGrams,
        multiplier: servingMultiplier,
      );
      values.add('$localizedName — ${quantity.text}');
    }
    for (final addition
        in entry.memberAdditions[memberId] ?? const <PersonalMealAddition>[]) {
      final localizedAdditionName = translations.localizedFoodName(
        name: addition.name,
        locale: locale,
      );
      final quantity = IngredientQuantityFormatter.format(
        name: addition.name,
        amount: addition.grams,
        unit: 'г',
        weightGrams: addition.grams,
        multiplier: 1,
      );
      values.add('+ $localizedAdditionName — ${quantity.text}');
    }
    return values.join(' · ');
  }

  double? _memberDayCalories(int day, int memberId) {
    var total = 0.0;
    for (final entry in _plan!.entries.where((entry) => entry.day == day)) {
      final portion = entry.portions[memberId] ?? 0;
      if (portion <= 0) {
        continue;
      }
      final recipe = _recipes[entry.recipeId];
      if (recipe == null) {
        continue;
      }
      final nutrition = WeeklyShoppingCalculator.nutrition(
        entry: entry,
        ingredients: _forRecipe(recipe.id),
        replacements: _ingredientNutrition,
        memberId: memberId,
      );
      total += nutrition?.calories ?? recipe.caloriesPerServing * portion;
    }
    return total > 0 ? total : null;
  }

  Widget _dayBalance(int day) {
    final chips = <Widget>[];
    for (final member in _members) {
      try {
        final target = NutritionCalculator.calculate(member).calories;
        final actual = _memberDayCalories(day, member.id);
        if (actual == null) {
          continue;
        }
        final difference = actual - target;
        final close = difference.abs() <= target * 0.10;
        final sign = difference > 0 ? '+' : '';
        chips.add(
          Chip(
            avatar: Icon(
              close ? Icons.check_circle_outline : Icons.info_outline,
              size: 18,
              color: BrandColors.emeraldDeep,
            ),
            backgroundColor: const Color(0xFFF4EBDD),
            side: BorderSide(
              color: BrandColors.champagne.withValues(alpha: .38),
            ),
            labelStyle: const TextStyle(
              color: BrandColors.emeraldDeep,
              fontWeight: FontWeight.w600,
            ),
            label: Text(
              '${member.name}: ${actual.round()} / ${target.round()} ккал '
              '($sign${difference.round()})',
            ),
          ),
        );
      } catch (_) {
        // A daily target is unavailable until the profile is complete.
      }
    }
    if (chips.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(spacing: 8, runSpacing: 6, children: chips),
      ),
    );
  }

  Widget _mealTile(int day, MealTime meal) {
    final entry = _entry(day, meal);
    final recipe = entry == null ? null : _recipes[entry.recipeId];
    if (entry == null || recipe == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          tileColor: _mealColor(meal),
          leading: Icon(_mealIcon(meal), color: AppColors.coralDark),
          title: Text(
            meal.title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: const Text('Выбрать блюдо'),
          trailing: const Icon(Icons.add_circle_outline_rounded),
          onTap: () => _choose(day, meal),
        ),
      );
    }
    final result = _compatibility(recipe);
    final recipeImage = RecipeImage.assetForName(recipe.name);
    final adaptationMessages = _adaptationMessages(entry, result);
    final personalCookingSteps = _personalCookingSteps(entry, result);
    final nutrition = WeeklyShoppingCalculator.nutrition(
      entry: entry,
      ingredients: _forRecipe(recipe.id),
      replacements: _ingredientNutrition,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
      child: Container(
        decoration: BoxDecoration(
          color: _mealColor(meal),
          borderRadius: BorderRadius.circular(18),
        ),
        child: ExpansionTile(
          key: ValueKey('$day-${meal.name}-${recipe.id}'),
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 52,
              height: 52,
              child: recipeImage == null
                  ? ColoredBox(
                      color: Colors.white.withValues(alpha: .78),
                      child: Icon(_mealIcon(meal), color: AppColors.coralDark),
                    )
                  : Image.asset(recipeImage, fit: BoxFit.cover),
            ),
          ),
          title: Text(
            recipe.name,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            adaptationMessages.isNotEmpty
                ? adaptationMessages.join(' · ')
                : result.level == MealCompatibilityLevel.compatible
                ? 'Для всей семьи · ${recipe.prepMinutes ?? '?'} мин'
                : 'Проверьте ограничения каждого участника',
          ),
          children: [
            _recipeGuide(
              entry: entry,
              recipe: recipe,
              personalCookingSteps: personalCookingSteps,
            ),
            for (final message in adaptationMessages)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(message),
              ),
            if (nutrition != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Text(
                  'На всю семью: ${nutrition.calories.round()} ккал · '
                  'Б ${nutrition.protein.round()} · Ж ${nutrition.fat.round()} · '
                  'У ${nutrition.carbs.round()} г',
                ),
              ),
            for (final member in _members) ...[
              ListTile(
                title: Text(member.name),
                subtitle: Text(
                  (entry.portions[member.id] ?? 0) == 0
                      ? 'Не участвует в этом приёме пищи'
                      : '${_memberNutritionLabel(entry, recipe, member.id).replaceFirst(' · ', '')}\n'
                            '${_memberIngredientAmounts(entry, recipe, member.id)}',
                ),
                trailing: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    IconButton(
                      tooltip: context.tr('Меньше'),
                      icon: const Icon(Icons.remove),
                      onPressed: () {
                        final portions = {...entry.portions};
                        final previous = portions[member.id] ?? 0;
                        portions[member.id] = previous < 0.5
                            ? 0
                            : previous - 0.5;
                        _replaceEntry(
                          WeeklyMealEntry(
                            day: day,
                            meal: meal,
                            recipeId: recipe.id,
                            portions: portions,
                            replacements: {...entry.replacements},
                            memberReplacements: _copyMemberReplacements(entry),
                            memberAdditions: _copyMemberAdditions(entry),
                          ),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: context.tr('Больше'),
                      icon: const Icon(Icons.add),
                      onPressed:
                          (entry.portions[member.id] ?? 0) >=
                              _maximumPortionsForMember(
                                member.id,
                                meal,
                                entry.recipeId,
                              )
                          ? null
                          : () {
                              final portions = {...entry.portions};
                              portions[member.id] =
                                  ((portions[member.id] ?? 0) + 0.5)
                                      .clamp(
                                        0,
                                        _maximumPortionsForMember(
                                          member.id,
                                          meal,
                                          entry.recipeId,
                                        ),
                                      )
                                      .toDouble();
                              _replaceEntry(
                                WeeklyMealEntry(
                                  day: day,
                                  meal: meal,
                                  recipeId: recipe.id,
                                  portions: portions,
                                  replacements: {...entry.replacements},
                                  memberReplacements: _copyMemberReplacements(
                                    entry,
                                  ),
                                  memberAdditions: _copyMemberAdditions(entry),
                                ),
                              );
                            },
                    ),
                  ],
                ),
              ),
              if ((entry.portions[member.id] ?? 0) > 0)
                for (final ingredient
                    in _ingredients[recipe.id] ?? <RecipeIngredient>[])
                  if (_showReplacementControl(
                    entry,
                    result,
                    ingredient,
                    member,
                  ))
                    _replacementMenu(entry, ingredient, member),
            ],
            if (result.level != MealCompatibilityLevel.compatible)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Замены необходимо проверить для каждого члена семьи. '
                  'При аллергии или непереносимости рецепт не используйте '
                  'без проверки всех ингредиентов и способа приготовления.',
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => _choose(day, meal),
                  child: const Text('Другой рецепт'),
                ),
                TextButton(
                  onPressed: () {
                    setState(() => _plan!.entries.remove(entry));
                    _save();
                  },
                  child: const Text('Убрать'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _mealIcon(MealTime meal) => switch (meal) {
    MealTime.breakfast => Icons.free_breakfast_rounded,
    MealTime.lunch => Icons.lunch_dining_rounded,
    MealTime.dinner => Icons.dinner_dining_rounded,
    MealTime.snack => Icons.apple_rounded,
  };

  Color _mealColor(MealTime meal) => switch (meal) {
    MealTime.breakfast => const Color(0xFFFFF3CF),
    MealTime.lunch => const Color(0xFFE8F2E6),
    MealTime.dinner => const Color(0xFFFFE7DE),
    MealTime.snack => const Color(0xFFE9EEFA),
  };

  Widget _recipeGuide({
    required WeeklyMealEntry entry,
    required Recipe recipe,
    required List<String> personalCookingSteps,
  }) {
    final locale = Localizations.localeOf(context);
    final translations = AppTranslations.instance;
    final ingredients = _ingredients[recipe.id] ?? <RecipeIngredient>[];
    final translatedInstructions = translations.translate(
      recipe.instructions,
      locale,
    );
    final instructionSteps = translatedInstructions
        .split(RegExp(r'\r?\n'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Рецепт', style: Theme.of(context).textTheme.titleMedium),
          if (recipe.description.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(translations.translate(recipe.description.trim(), locale)),
          ],
          const SizedBox(height: 12),
          Text(
            'Ингредиенты для всей семьи',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          for (final ingredient in ingredients)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                '• ${translations.localizedFoodName(name: ingredient.name, locale: locale)} — '
                '${IngredientQuantityFormatter.format(name: ingredient.name, amount: ingredient.amount, unit: ingredient.unit, weightGrams: ingredient.weightGrams, multiplier: entry.totalPortions / recipe.servings, forCooking: true).text}',
              ),
            ),
          if (personalCookingSteps.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Сначала: индивидуальные количества',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            for (var index = 0; index < personalCookingSteps.length; index++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text('${index + 1}. ${personalCookingSteps[index]}'),
              ),
          ],
          if (instructionSteps.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Приготовление',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (personalCookingSteps.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 4, bottom: 4),
                child: Text(
                  'Общие шаги выполняйте с учётом индивидуальных количеств выше.',
                ),
              ),
            for (final step in instructionSteps)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text(step),
              ),
          ],
        ],
      ),
    );
  }

  List<String> _personalCookingSteps(
    WeeklyMealEntry entry,
    FamilyMealCompatibilityResult result,
  ) {
    final steps = <String>[];
    for (final person in result.members) {
      if ((entry.portions[person.memberId] ?? 0) <= 0) {
        continue;
      }
      if (person.hardRestrictions.isNotEmpty) {
        steps.add(
          'Для ${person.memberName} это блюдо не готовить: '
          '${person.hardRestrictions.join(', ')}. Выберите другое блюдо.',
        );
        continue;
      }
      for (final match in person.allergyIngredientMatches.entries) {
        final replacement = entry.replacementFor(person.memberId, match.key);
        if (replacement == WeeklyMealEntry.omitIngredient) {
          steps.add(
            'До добавления ${match.key} отделите и закройте порцию для '
            '${person.memberName} чистыми приборами. В неё ${match.key} не '
            'добавлять. Только затем добавьте ингредиент остальным.',
          );
        } else if (replacement != null) {
          steps.add(
            'Отдельно приготовьте порцию для ${person.memberName}: вместо '
            '${match.key} используйте $replacement. Не допускайте контакта '
            'с ${match.key} и используйте отдельные чистые приборы.',
          );
        } else {
          steps.add(
            'Для ${person.memberName} безопасная замена ${match.key} не '
            'определена. Эту порцию не готовьте, выберите другое блюдо.',
          );
        }
      }
      for (final match in person.dislikedIngredientMatches.entries) {
        final replacement = entry.replacementFor(person.memberId, match.key);
        if (replacement != null &&
            replacement != WeeklyMealEntry.omitIngredient) {
          steps.add(
            'Для ${person.memberName} приготовьте отдельную порцию: '
            '${match.key} замените на $replacement.',
          );
        }
      }
    }
    return steps.toSet().toList();
  }

  List<String> _adaptationMessages(
    WeeklyMealEntry entry,
    FamilyMealCompatibilityResult result,
  ) {
    final locale = Localizations.localeOf(context);
    final translations = AppTranslations.instance;
    String foodName(String name) =>
        translations.localizedFoodName(name: name, locale: locale);
    final messages = <String>[];
    for (final person in result.members) {
      if (person.hardRestrictions.isNotEmpty) {
        messages.add(
          'Для ${person.memberName}: ${person.hardRestrictions.join(', ')}. '
          'Это блюдо использовать нельзя.',
        );
        continue;
      }
      for (final match in person.allergyIngredientMatches.entries) {
        final replacement = entry.replacementFor(person.memberId, match.key);
        if (replacement == WeeklyMealEntry.omitIngredient) {
          messages.add(
            'Для ${person.memberName}: аллергия на ${foodName(match.value)}. '
            '${foodName(match.key)} исключено из отдельной порции. Готовить отдельно, '
            'не допуская контакта с аллергеном.',
          );
        } else if (replacement != null) {
          messages.add(
            'Для ${person.memberName}: аллергия на ${foodName(match.value)}. '
            '${foodName(match.key)} → ${foodName(replacement)} в отдельной порции. Готовить '
            'отдельно, не допуская контакта с аллергеном.',
          );
        } else {
          messages.add(
            'Для ${person.memberName}: аллергия на ${foodName(match.value)}. '
            'Безопасно изменить ${foodName(match.key)} автоматически нельзя — '
            'нужно выбрать другое блюдо для этого человека.',
          );
        }
      }
      for (final match in person.dislikedIngredientMatches.entries) {
        final replacement = entry.replacementFor(person.memberId, match.key);
        if (replacement == null) {
          messages.add(
            'Для ${person.memberName}: не любит ${foodName(match.value)}. '
            'Для ${foodName(match.key)} требуется замена.',
          );
        } else {
          messages.add(
            'Для ${person.memberName}: не любит ${foodName(match.value)}. '
            '${foodName(match.key)} → ${foodName(replacement)}.',
          );
        }
      }
      if (person.dislikedIngredientMatches.isEmpty &&
          person.adaptationSuggestions.isNotEmpty) {
        messages.add(
          'Для ${person.memberName}: ${person.adaptationSuggestions.first}.',
        );
      }
    }
    return messages.toSet().toList();
  }

  Widget _replacementMenu(
    WeeklyMealEntry entry,
    RecipeIngredient ingredient,
    FamilyMember member,
  ) {
    final locale = Localizations.localeOf(context);
    final translations = AppTranslations.instance;
    if (_planned(ingredient, 1).grams == null) return const SizedBox.shrink();
    final candidates =
        (IngredientSuggestions.alternatives[ingredient.name] ??
                const <String>[])
            .where(
              (name) =>
                  _ingredientNutrition.containsKey(
                    WeeklyShoppingCalculator.normalize(name),
                  ) &&
                  !_conflictsWithMember(name, member),
            )
            .toList();
    final current = entry.replacementFor(member.id, ingredient.name);
    final ingredientLabel = translations.localizedFoodName(
      name: ingredient.name,
      locale: locale,
    );
    final currentLabel = current == WeeklyMealEntry.omitIngredient
        ? translations.translate('исключить из порции', locale)
        : current == null || current.isEmpty
        ? translations.translate('без замены', locale)
        : translations.localizedFoodName(name: current, locale: locale);
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 32, right: 16),
      title: Text('${member.name}: $ingredientLabel → $currentLabel'),
      subtitle: const Text(
        'Количество по весу 1:1. Проверьте аллергию, '
        'диету и приготовление перед подтверждением.',
      ),
      trailing: PopupMenuButton<String>(
        tooltip: context.tr('Предложить замену'),
        onSelected: (value) async {
          var selected = value;
          if (value == '__choose_personal_product__') {
            final custom = await _choosePersonalReplacement(member);
            if (custom == null || !mounted) {
              return;
            }
            selected = custom;
          }
          final memberReplacements = _copyMemberReplacements(entry);
          (memberReplacements[member.id] ??= {})[ingredient.name] = selected;
          _replaceEntry(
            WeeklyMealEntry(
              day: entry.day,
              meal: entry.meal,
              recipeId: entry.recipeId,
              portions: {...entry.portions},
              replacements: {...entry.replacements},
              memberReplacements: memberReplacements,
              memberAdditions: _copyMemberAdditions(entry),
            ),
            balanceDay: true,
          );
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: '', child: Text('Без замены')),
          const PopupMenuItem(
            value: WeeklyMealEntry.omitIngredient,
            child: Text('Исключить из персональной порции'),
          ),
          for (final name in candidates)
            PopupMenuItem(
              value: name,
              child: Text(
                translations.localizedFoodName(name: name, locale: locale),
              ),
            ),
          const PopupMenuItem(
            value: '__choose_personal_product__',
            child: Text('Найти другой продукт…'),
          ),
        ],
      ),
    );
  }

  bool _showReplacementControl(
    WeeklyMealEntry entry,
    FamilyMealCompatibilityResult result,
    RecipeIngredient ingredient,
    FamilyMember member,
  ) {
    if (IngredientSuggestions.alternatives.containsKey(ingredient.name) ||
        (entry.memberReplacements[member.id]?.containsKey(ingredient.name) ??
            false)) {
      return true;
    }
    final person = result.members
        .where((item) => item.memberId == member.id)
        .first;
    return person.allergyIngredientMatches.containsKey(ingredient.name) ||
        person.dislikedIngredientMatches.containsKey(ingredient.name);
  }

  Future<String?> _choosePersonalReplacement(FamilyMember member) async {
    final controller = TextEditingController();
    var query = '';
    try {
      final dialogRoute = DialogRoute<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            final names =
                _ingredientNutrition.values
                    .map((item) => item.name)
                    .toSet()
                    .where((name) {
                      final normalized = WeeklyShoppingCalculator.normalize(
                        name,
                      );
                      return query.isNotEmpty &&
                          normalized.contains(query) &&
                          !_conflictsWithMember(name, member);
                    })
                    .take(40)
                    .toList()
                  ..sort();
            return AlertDialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              title: Text('Замена для ${member.name}'),
              content: SizedBox(
                width: double.maxFinite,
                height: MediaQuery.sizeOf(context).height < 720 ? 330 : 420,
                child: Column(
                  children: [
                    TextField(
                      controller: controller,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: dialogContext.tr(
                          'Введите название продукта',
                        ),
                        prefixIcon: const Icon(Icons.search),
                      ),
                      onChanged: (value) => setDialogState(() {
                        final canonical = AppTranslations.instance
                            .canonicalFoodQuery(
                              value,
                              Localizations.localeOf(dialogContext),
                            );
                        query = WeeklyShoppingCalculator.normalize(canonical);
                      }),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: query.isEmpty
                          ? const Center(
                              child: Text('Начните вводить название'),
                            )
                          : names.isEmpty
                          ? const Center(child: Text('Ничего не найдено'))
                          : ListView.builder(
                              itemCount: names.length,
                              itemBuilder: (_, index) => ListTile(
                                title: Text(names[index]),
                                onTap: () =>
                                    Navigator.pop(dialogContext, names[index]),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Отмена'),
                ),
              ],
            );
          },
        ),
      );
      final result = await Navigator.of(context).push(dialogRoute);
      await dialogRoute.completed;
      return result;
    } finally {
      controller.dispose();
    }
  }

  bool _conflictsWithMember(String candidate, FamilyMember member) {
    final name = WeeklyShoppingCalculator.normalize(candidate);
    final related = <String>[
      name,
      if (name == 'тофу') 'соев',
      if (name == 'миндаль') 'орех',
      if (RegExp(r'сыр|йогурт|творог|кефир|сливк').hasMatch(name)) 'молок',
      if (name.contains('яйц')) 'яйц',
      if (name.contains('рыб') || name == 'лосось') 'рыб',
      if (name.contains('индейк') || name.contains('курин')) 'птиц',
    ];
    for (final source in [
      member.allergies,
      member.intolerances,
      member.dislikedFoods,
    ]) {
      for (final term in _terms(source)) {
        if (related.any(
          (value) => value.contains(term) || term.contains(value),
        )) {
          return true;
        }
      }
    }
    if (member.dietType == 'vegan' &&
        RegExp(
          r'сыр|яйц|молок|йогурт|творог|кефир|сливк|индейк|курин|говядин|рыб|лосос',
        ).hasMatch(name)) {
      return true;
    }

    if (member.dietType == 'keto' &&
        RegExp(r'картоф|рис|паста|греч|банан').hasMatch(name)) {
      return true;
    }
    return false;
  }

  List<String> _terms(String? value) {
    if (value == null || value.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(value);
      if (decoded is List) {
        return decoded
            .map((item) => WeeklyShoppingCalculator.normalize('$item'))
            .where((item) => item.isNotEmpty)
            .toList();
      }
    } catch (_) {
      /* Legacy profiles use comma-separated text. */
    }
    return value
        .split(RegExp(r'[,;\n]'))
        .map(WeeklyShoppingCalculator.normalize)
        .where((item) => item.isNotEmpty)
        .toList();
  }

  Future<void> _copyToClipboard(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copyMenu() async {
    final end = DateUtils.addDaysToDate(_weekStart, 6);
    final buffer = StringBuffer(
      'Меню на ${_weekStart.day}.${_weekStart.month}.${_weekStart.year}'
      '–${end.day}.${end.month}.${end.year}\n',
    );
    for (var day = 0; day < 7; day++) {
      final date = DateUtils.addDaysToDate(_weekStart, day);
      buffer.writeln('\n${_weekday(day)}, ${date.day}.${date.month}');
      for (final meal in MealTime.dailyOrder) {
        final entry = _entry(day, meal);
        final recipe = entry == null ? null : _recipes[entry.recipeId];
        if (entry == null || recipe == null) {
          buffer.writeln('${meal.title}: не выбрано');
          continue;
        }
        buffer.writeln('${meal.title}: ${recipe.name}');
        for (final member in _members) {
          final portion = entry.portions[member.id] ?? 0;
          if (portion <= 0) {
            buffer.writeln('  ${member.name}: не участвует');
            continue;
          }
          final nutrition = _memberNutritionLabel(
            entry,
            recipe,
            member.id,
          ).replaceFirst(' · ', '');
          buffer.writeln(
            '  ${member.name}: ${_quantity(portion)} порц.'
            '${nutrition.isEmpty ? '' : ' · $nutrition'}',
          );
          final ingredients = _memberIngredientAmounts(
            entry,
            recipe,
            member.id,
          );
          if (ingredients.isNotEmpty) {
            buffer.writeln('    $ingredients');
          }
        }
      }
    }
    final localized = AppTranslations.instance.translate(
      buffer.toString().trim(),
      Localizations.localeOf(context),
    );
    await _copyToClipboard(localized, 'Меню скопировано');
  }

  Future<void> _copyShoppingList() async {
    final rows = WeeklyShoppingCalculator.calculate(
      entries: _plan!.entries,
      ingredients: {for (final id in _recipes.keys) id: _forRecipe(id)},
      pantry: [
        for (final item in _pantry)
          PantryStock(
            item.name,
            item.weightGrams ?? pantryWeightGrams(item.amount, item.unit),
          ),
      ],
      replacementIngredients: _ingredientNutrition,
    );
    final end = DateUtils.addDaysToDate(_weekStart, 6);
    final buffer = StringBuffer(
      'Покупки на ${_weekStart.day}.${_weekStart.month}.${_weekStart.year}'
      '–${end.day}.${end.month}.${end.year}\n',
    );
    if (rows.isEmpty) {
      buffer.writeln('Список пуст');
    } else {
      for (final row in rows) {
        final required = '${_quantity(row.required)} ${row.unit}';
        final toBuy = row.toBuy == 0
            ? 'есть дома'
            : 'купить ${_quantity(row.toBuy)} ${row.unit}';
        buffer.write('${row.name} — нужно $required, $toBuy');
        if (row.available > 0) {
          buffer.write(', дома ${_quantity(row.available)} г');
        }
        if (!row.stockVerified) {
          buffer.write(' (запас проверить вручную)');
        }
        buffer.writeln();
      }
    }
    final localized = AppTranslations.instance.translate(
      buffer.toString().trim(),
      Localizations.localeOf(context),
    );
    await _copyToClipboard(localized, 'Список покупок скопирован');
  }

  Widget _shopping() {
    final rows = WeeklyShoppingCalculator.calculate(
      entries: _plan!.entries,
      ingredients: {for (final id in _recipes.keys) id: _forRecipe(id)},
      pantry: [
        for (final item in _pantry)
          PantryStock(
            item.name,
            item.weightGrams ?? pantryWeightGrams(item.amount, item.unit),
          ),
      ],
      replacementIngredients: _ingredientNutrition,
    );
    return _brandScrollbar(
      controller: _shoppingScrollController,
      child: ListView(
        controller: _shoppingScrollController,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: TextButton.icon(
                onPressed: _copyShoppingList,
                style: TextButton.styleFrom(
                  foregroundColor: BrandColors.champagne,
                ),
                icon: const Icon(Icons.copy),
                label: const Text('Копировать покупки'),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Список рассчитан на выбранное количество еды за 7 дней. '
              'Из продуктов дома вычитается только точное совпадение названия '
              'с известным весом. Покупки ещё не отмечены как совершённые.',
              style: TextStyle(color: BrandColors.mutedOnDark),
            ),
          ),
          if (rows.isEmpty)
            const ListTile(
              title: Text(
                'Выберите рецепты на неделю',
                style: TextStyle(color: BrandColors.champagneLight),
              ),
            ),
          for (final row in rows) ...[
            Card(
              color: BrandColors.emeraldLight.withValues(alpha: .78),
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: BrandColors.champagne.withValues(alpha: .34),
                ),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 7,
                ),
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: row.toBuy == 0
                        ? AppColors.sageSoft
                        : AppColors.honeySoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    row.toBuy == 0
                        ? Icons.check_rounded
                        : Icons.shopping_basket_outlined,
                    color: row.toBuy == 0
                        ? AppColors.sage
                        : const Color(0xFF9A6811),
                  ),
                ),
                title: Text(
                  row.name,
                  style: const TextStyle(
                    color: BrandColors.champagneLight,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  'На неделю ${_quantity(row.required)} ${row.unit}'
                  '${row.available > 0 ? ', дома ${_quantity(row.available)} г' : ''}'
                  '${row.stockVerified ? '' : ' · запас проверьте вручную'}',
                  style: const TextStyle(color: BrandColors.mutedOnDark),
                ),
                trailing: Text(
                  row.toBuy == 0
                      ? 'Есть'
                      : '${_quantity(row.toBuy)}\n${row.unit}',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: row.toBuy == 0
                        ? const Color(0xFFB8D8BD)
                        : BrandColors.champagne,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 9),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final end = DateUtils.addDaysToDate(_weekStart, 6);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: BrandColors.emeraldDeep,
          foregroundColor: BrandColors.champagneLight,
          titleTextStyle: const TextStyle(
            color: BrandColors.champagneLight,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
          title: const Text('Семейное меню'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Container(
              color: BrandColors.emeraldLight,
              child: const TabBar(
                labelColor: BrandColors.champagneLight,
                unselectedLabelColor: BrandColors.mutedOnDark,
                indicatorColor: BrandColors.champagne,
                dividerColor: Colors.transparent,
                tabs: [
                  Tab(
                    height: 48,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.restaurant_menu_rounded),
                        SizedBox(width: 7),
                        Text('Меню'),
                      ],
                    ),
                  ),
                  Tab(
                    height: 48,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.shopping_bag_outlined),
                        SizedBox(width: 7),
                        Text('Покупки'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        backgroundColor: BrandColors.emeraldDeep,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [BrandColors.emerald, BrandColors.emeraldDeep],
            ),
          ),
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(
                    color: BrandColors.champagne,
                  ),
                )
              : _error != null
              ? Center(
                  child: Text(
                    'Ошибка загрузки: $_error',
                    style: const TextStyle(color: BrandColors.champagneLight),
                  ),
                )
              : TabBarView(
                  children: [
                    ResponsivePage(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .07),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: BrandColors.champagne.withValues(
                                  alpha: .38,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                IconButton(
                                  color: BrandColors.champagne,
                                  tooltip: context.tr('Предыдущая неделя'),
                                  onPressed: () => _changeWeek(-1),
                                  icon: const Icon(Icons.chevron_left_rounded),
                                ),
                                Expanded(
                                  child: Column(
                                    children: [
                                      const Text(
                                        'Неделя',
                                        style: TextStyle(
                                          color: BrandColors.mutedOnDark,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Text(
                                          '${_weekStart.day}.${_weekStart.month}–${end.day}.${end.month}.${end.year}',
                                          style: const TextStyle(
                                            color: BrandColors.champagneLight,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  color: BrandColors.champagne,
                                  tooltip: context.tr('Следующая неделя'),
                                  onPressed: () => _changeWeek(1),
                                  icon: const Icon(Icons.chevron_right_rounded),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                FilledButton.tonalIcon(
                                  onPressed: _fillWeek,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: BrandColors.champagne,
                                    foregroundColor: BrandColors.emeraldDeep,
                                  ),
                                  icon: const Icon(Icons.auto_awesome_rounded),
                                  label: const Text('Заполнить неделю'),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: _configureMeals,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: BrandColors.champagneLight,
                                    side: BorderSide(
                                      color: BrandColors.champagne.withValues(
                                        alpha: .55,
                                      ),
                                    ),
                                  ),
                                  icon: const Icon(Icons.tune_rounded),
                                  label: const Text('Приёмы пищи'),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: _copyMenu,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: BrandColors.champagneLight,
                                    side: BorderSide(
                                      color: BrandColors.champagne.withValues(
                                        alpha: .55,
                                      ),
                                    ),
                                  ),
                                  icon: const Icon(Icons.copy_rounded),
                                  label: const Text('Копировать'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (_profileChanges != null) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: BrandColors.emeraldLight,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: BrandColors.champagne.withValues(
                                    alpha: .42,
                                  ),
                                ),
                              ),
                              child: Wrap(
                                spacing: 12,
                                runSpacing: 10,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                alignment: WrapAlignment.spaceBetween,
                                children: [
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 560,
                                    ),
                                    child: Text(
                                      _profileChanges!.affectsPreferences
                                          ? 'Профиль или предпочтения изменились. '
                                                'Меню нужно адаптировать.'
                                          : 'Вес, цель или активность изменились. '
                                                'Порции нужно пересчитать.',
                                      style: const TextStyle(
                                        color: BrandColors.champagneLight,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  FilledButton.tonalIcon(
                                    onPressed: _reviewProfileChanges,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: BrandColors.champagne,
                                      foregroundColor: BrandColors.emeraldDeep,
                                    ),
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text('Обновить меню'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          _menuDayNavigation(),
                          const SizedBox(height: 4),
                          Expanded(
                            child: _brandScrollbar(
                              controller: _menuScrollController,
                              child: SingleChildScrollView(
                                controller: _menuScrollController,
                                padding: const EdgeInsets.only(bottom: 28),
                                child: _buildWeekDays(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ResponsivePage(
                      padding: EdgeInsets.zero,
                      child: _shopping(),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildWeekDays() {
    return Column(
      children: List.generate(_menuDayKeys.length, (day) {
        final date = DateUtils.addDaysToDate(_weekStart, day);
        final isToday = DateUtils.isSameDay(date, DateTime.now());
        return Padding(
          key: _menuDayKeys[day],
          padding: const EdgeInsets.only(bottom: 12),
          child: Card(
            color: BrandColors.emeraldLight.withValues(alpha: .78),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(color: BrandColors.champagne.withValues(alpha: .5)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Container(
                  color: isToday
                      ? BrandColors.emeraldLight
                      : const Color(0xFF174C3D),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: BrandColors.champagne,
                      foregroundColor: BrandColors.emeraldDeep,
                      child: Text(
                        '${date.day}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    title: Text(
                      _weekday(day),
                      style: const TextStyle(
                        color: BrandColors.champagneLight,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      '${date.day}.${date.month}.${date.year}',
                      style: const TextStyle(color: BrandColors.mutedOnDark),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                  child: _dayBalance(day),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 6),
                    child: TextButton.icon(
                      onPressed: () => _balanceDayWithRecipeReplacement(day),
                      icon: const Icon(Icons.balance_rounded),
                      style: TextButton.styleFrom(
                        foregroundColor: BrandColors.champagne,
                      ),
                      label: const Text('Сбалансировать день'),
                    ),
                  ),
                ),
                for (final meal in MealTime.dailyOrder)
                  _mealTile(day, meal),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _menuDayNavigation() {
    final localizations = MaterialLocalizations.of(context);
    return Row(
      children: [
        for (var day = 0; day < _menuDayKeys.length; day++)
          Expanded(child: _menuDayButton(day, localizations)),
      ],
    );
  }

  Widget _menuDayButton(int day, MaterialLocalizations localizations) {
    final date = DateUtils.addDaysToDate(_weekStart, day);
    final weekday = localizations.narrowWeekdays[date.weekday % 7];
    final label = localizations.formatFullDate(date);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        child: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: BrandColors.champagneLight,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(vertical: 4),
          ),
          onPressed: () {
            final target = _menuDayKeys[day].currentContext;
            if (target == null) return;
            Scrollable.ensureVisible(
              target,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOut,
            );
          },
          child: ExcludeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(weekday),
                Text('${date.day}'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _weekday(int day) => const [
    'Воскресенье',
    'Понедельник',
    'Вторник',
    'Среда',
    'Четверг',
    'Пятница',
    'Суббота',
  ][day];
}
