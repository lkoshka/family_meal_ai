import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../services/daily_menu_balancer.dart';
import '../services/family_meal_compatibility_service.dart';
import '../services/ingredient_quantity_formatter.dart';
import '../services/nutrition_calculator.dart';
import '../services/pantry_nutrition.dart';
import '../services/weekly_auto_planner.dart';
import '../services/weekly_meal_plan.dart';

class WeeklyPlanScreen extends StatefulWidget {
  const WeeklyPlanScreen({super.key, required this.familyId});
  final int familyId;

  @override
  State<WeeklyPlanScreen> createState() => _WeeklyPlanScreenState();
}

class _WeeklyPlanScreenState extends State<WeeklyPlanScreen> {
  final AppDatabase _database = AppDatabase();
  final _recipes = <int, Recipe>{};
  final _ingredients = <int, List<RecipeIngredient>>{};
  final _ingredientNutrition = <String, PlannedIngredient>{};
  List<FamilyMember> _members = [];
  List<PantryProduct> _pantry = [];
  late DateTime _monday = WeeklyMealPlan.weekStart(DateTime.now());
  WeeklyMealPlan? _plan;
  WeeklyMealSchedule? _mealSchedule;
  Future<void> _pendingSave = Future<void>.value();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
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
      final plan = await _readWeek(_monday);
      final schedule = await _readSchedule(members);
      if (!mounted) return;
      setState(() {
        _recipes.addEntries(
          recipes.map((recipe) => MapEntry(recipe.id, recipe)),
        );
        _ingredients.addAll(ingredients);
        _ingredientNutrition.addAll(nutrition);
        _members = members;
        _pantry = pantry;
        _plan = plan;
        _mealSchedule = schedule;
        _loading = false;
      });
      final clamped = _clampLegacyPortions();
      final adapted = _applyAutomaticPlanReplacements();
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

  Future<WeeklyMealPlan> _readWeek(DateTime monday) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(
      WeeklyMealPlan.storageKey(widget.familyId, monday),
    );
    return saved == null
        ? WeeklyMealPlan(monday: monday)
        : WeeklyMealPlan.decode(saved, monday);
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
    final monday = _monday.add(Duration(days: weeks * 7));
    try {
      final plan = await _readWeek(monday);
      if (!mounted) return;
      setState(() {
        _monday = monday;
        _plan = plan;
      });
      final clamped = _clampLegacyPortions();
      final adapted = _applyAutomaticPlanReplacements();
      if (clamped || adapted) {
        _save();
      }
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  void _save() {
    final key = WeeklyMealPlan.storageKey(widget.familyId, _monday);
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
          .clamp(0.5, DailyMenuBalancer.maximumPortions(meal))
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

  bool _applyAutomaticPlanReplacements() {
    var changed = false;
    for (final entry in _plan!.entries) {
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
      final maximum = DailyMenuBalancer.maximumPortions(entry.meal);
      for (final person in entry.portions.entries.toList()) {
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
      );
      for (final entry in entries.values) {
        entry.portions[profile.memberId] = balanced.portions[entry.meal] ?? 0;
      }
    }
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
      final used = <String>{};
      for (final entry in entries) {
        for (final addition
            in entry.memberAdditions[member.id] ??
                const <PersonalMealAddition>[]) {
          used.add(WeeklyShoppingCalculator.normalize(addition.name));
        }
      }
      for (var attempt = 0; attempt < 8; attempt++) {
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
        var bestError = missing.abs();
        for (final entry in entries) {
          if ((entry.portions[member.id] ?? 0) <= 0 ||
              !_mealSchedule!.enabled(member.id, entry.meal)) {
            continue;
          }
          for (final suggestion in _extraSuggestions(entry.meal)) {
            final key = WeeklyShoppingCalculator.normalize(suggestion.name);
            if (used.contains(key) ||
                _conflictsWithMember(suggestion.name, member)) {
              continue;
            }
            final grams = suggestion.grams;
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
            if (member.dietType == 'keto' && product.carbsPer100g! > 12) {
              continue;
            }
            final calories = caloriesPer100g * grams / 100;
            final error = (missing - calories).abs();
            if (error + 0.001 < bestError) {
              bestError = error;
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
        actual += selected.calories;
      }
    }
  }

  List<({String name, double grams})> _extraSuggestions(MealTime meal) =>
      switch (meal) {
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
        MealTime.lunch || MealTime.dinner => const [
          (name: 'Авокадо', grams: 100),
          (name: 'Сыр чеддер', grams: 40),
          (name: 'Натуральный йогурт', grams: 200),
          (name: 'Творог', grams: 150),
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
            _fitsMeal(recipe.name, entry.meal) &&
            _compatibility(recipe).level == MealCompatibilityLevel.compatible;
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

  void _balanceDayWithRecipeReplacement(int day) {
    var message = 'Основные блюда и персональные дополнения пересчитаны.';
    setState(() {
      _recalculateDay(day);
      final changed = <String>[];
      // Compare the complete day, including personal additions. A recipe
      // with more calories on paper may leave another member worse off.
      for (var change = 0; change < 2; change++) {
        final profiles = _dailyBalanceProfiles(day);
        final options = _dayReplacementOptions(day, profiles);
        final original = _plan!.entries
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
            ..clear()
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
      if (changed.isNotEmpty) message += ' ${changed.join('; ')}.';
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
      for (final recipe in _recipes.values) recipe.id: _compatibility(recipe),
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
                return recipe.name.toLowerCase().contains(
                  query.text.trim().toLowerCase(),
                );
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
            title: Text('${meal.title}: выбрать рецепт'),
            content: SizedBox(
              width: 500,
              height: 440,
              child: Column(
                children: [
                  TextField(
                    controller: query,
                    onChanged: (_) => refresh(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Поиск рецепта',
                      prefixIcon: Icon(Icons.search),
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
                          if (_fitsMeal(recipe.name, meal))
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

  bool _fitsMeal(String recipeName, MealTime meal) {
    final name = recipeName.toLowerCase();
    final breakfast = RegExp(r'омлет|яичниц|каша|йогурт|творог|блин|вафл');
    final snack = RegExp(r'салат|йогурт|творог|яблок|банан|орех');
    return switch (meal) {
      MealTime.breakfast => breakfast.hasMatch(name),
      MealTime.snack => snack.hasMatch(name),
      MealTime.lunch || MealTime.dinner => !breakfast.hasMatch(name),
    };
  }

  void _fillWeek() {
    if (_members.isEmpty) {
      _showError('Сначала добавьте членов семьи');
      return;
    }
    final candidates = <AutoRecipeCandidate>[];
    for (final recipe in _recipes.values) {
      final result = _compatibility(recipe);
      if (result.level != MealCompatibilityLevel.compatible) {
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
    if (candidates.isEmpty) {
      _showError(
        'Нет рецептов, подходящих всей семье. Выберите вручную с адаптацией.',
      );
      return;
    }
    final usage = <int, int>{};
    for (final entry in _plan!.entries) {
      usage.update(entry.recipeId, (count) => count + 1, ifAbsent: () => 1);
    }
    final previousByMeal = <MealTime, int>{};
    setState(() {
      for (var day = 0; day < 7; day++) {
        for (final meal in MealTime.values) {
          final existing = _entry(day, meal);
          if (existing != null) {
            previousByMeal[meal] = existing.recipeId;
            continue;
          }
          if (!_mealSchedule!.anyoneEnabled(
            _members.map((member) => member.id),
            meal,
          )) {
            continue;
          }
          final unusedToday = candidates
              .where(
                (candidate) => !_plan!.entries.any(
                  (entry) => entry.day == day && entry.recipeId == candidate.id,
                ),
              )
              .toList();
          final selected = SmartWeeklyMenuSelector.choose(
            meal: meal,
            candidates: unusedToday.isEmpty ? candidates : unusedToday,
            usage: usage,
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
          previousByMeal[meal] = recipe.id;
        }
        _clearDayAdditions(day);
        _balanceDayInPlace(day);
        _addDayExtras(day);
      }
    });
    _save();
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
          title: const Text('Кто какие приёмы пищи ест'),
          content: SizedBox(
            width: 520,
            height: 460,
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
                  for (final meal in MealTime.values)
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

  String _quantity(double amount) => amount == amount.roundToDouble()
      ? amount.toStringAsFixed(0)
      : amount.toStringAsFixed(1);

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
      final quantity = IngredientQuantityFormatter.format(
        name: name,
        amount: ingredient.amount,
        unit: ingredient.unit,
        weightGrams: ingredient.weightGrams,
        multiplier: servingMultiplier,
      );
      values.add('$name — ${quantity.text}');
    }
    for (final addition
        in entry.memberAdditions[memberId] ?? const <PersonalMealAddition>[]) {
      final quantity = IngredientQuantityFormatter.format(
        name: addition.name,
        amount: addition.grams,
        unit: 'г',
        weightGrams: addition.grams,
        multiplier: 1,
      );
      values.add('+ ${addition.name} — ${quantity.text}');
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
      return ListTile(
        title: Text(meal.title),
        subtitle: const Text('Не выбрано'),
        trailing: const Icon(Icons.add),
        onTap: () => _choose(day, meal),
      );
    }
    final result = _compatibility(recipe);
    final adaptationMessages = _adaptationMessages(entry, result);
    final personalCookingSteps = _personalCookingSteps(entry, result);
    final nutrition = WeeklyShoppingCalculator.nutrition(
      entry: entry,
      ingredients: _forRecipe(recipe.id),
      replacements: _ingredientNutrition,
    );
    return ExpansionTile(
      key: ValueKey('$day-${meal.name}-${recipe.id}'),
      title: Text('${meal.title}: ${recipe.name}'),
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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
                  tooltip: 'Меньше',
                  icon: const Icon(Icons.remove),
                  onPressed: () {
                    final portions = {...entry.portions};
                    final previous = portions[member.id] ?? 0;
                    portions[member.id] = previous < 0.5 ? 0 : previous - 0.5;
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
                  tooltip: 'Больше',
                  icon: const Icon(Icons.add),
                  onPressed:
                      (entry.portions[member.id] ?? 0) >=
                          DailyMenuBalancer.maximumPortions(meal)
                      ? null
                      : () {
                          final portions = {...entry.portions};
                          portions[member
                              .id] = ((portions[member.id] ?? 0) + 0.5)
                              .clamp(0, DailyMenuBalancer.maximumPortions(meal))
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
              if (_showReplacementControl(entry, result, ingredient, member))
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
    );
  }

  Widget _recipeGuide({
    required WeeklyMealEntry entry,
    required Recipe recipe,
    required List<String> personalCookingSteps,
  }) {
    final ingredients = _ingredients[recipe.id] ?? <RecipeIngredient>[];
    final instructionSteps = recipe.instructions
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
            Text(recipe.description.trim()),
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
                '• ${ingredient.name} — '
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
            'Для ${person.memberName}: аллергия на ${match.value}. '
            '${match.key} исключено из отдельной порции. Готовить отдельно, '
            'не допуская контакта с аллергеном.',
          );
        } else if (replacement != null) {
          messages.add(
            'Для ${person.memberName}: аллергия на ${match.value}. '
            '${match.key} → $replacement в отдельной порции. Готовить '
            'отдельно, не допуская контакта с аллергеном.',
          );
        } else {
          messages.add(
            'Для ${person.memberName}: аллергия на ${match.value}. '
            'Безопасно изменить ${match.key} автоматически нельзя — '
            'нужно выбрать другое блюдо для этого человека.',
          );
        }
      }
      for (final match in person.dislikedIngredientMatches.entries) {
        final replacement = entry.replacementFor(person.memberId, match.key);
        if (replacement == null) {
          messages.add(
            'Для ${person.memberName}: не любит ${match.value}. '
            'Для ${match.key} требуется замена.',
          );
        } else {
          messages.add(
            'Для ${person.memberName}: не любит ${match.value}. '
            '${match.key} → $replacement.',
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
    final currentLabel = current == WeeklyMealEntry.omitIngredient
        ? 'исключить из порции'
        : current ?? 'без замены';
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 32, right: 16),
      title: Text('${member.name}: ${ingredient.name} → $currentLabel'),
      subtitle: const Text(
        'Количество по весу 1:1. Проверьте аллергию, '
        'диету и приготовление перед подтверждением.',
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'Предложить замену',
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
            PopupMenuItem(value: name, child: Text(name)),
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
      return await showDialog<String>(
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
              title: Text('Замена для ${member.name}'),
              content: SizedBox(
                width: double.maxFinite,
                height: 420,
                child: Column(
                  children: [
                    TextField(
                      controller: controller,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Введите название продукта',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (value) => setDialogState(() {
                        query = WeeklyShoppingCalculator.normalize(value);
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
    return ListView(
      children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Список рассчитан на выбранное количество еды за 7 дней. '
            'Из продуктов дома вычитается только точное совпадение названия '
            'с известным весом. Покупки ещё не отмечены как совершённые.',
          ),
        ),
        if (rows.isEmpty)
          const ListTile(title: Text('Выберите рецепты на неделю')),
        for (final row in rows)
          ListTile(
            title: Text(row.name),
            subtitle: Text(
              'На неделю ${_quantity(row.required)} ${row.unit}'
              '${row.available > 0 ? ', дома ${_quantity(row.available)} г' : ''}'
              '${row.stockVerified ? '' : ' · запас проверьте вручную'}',
            ),
            trailing: Text(
              row.toBuy == 0
                  ? 'Есть дома'
                  : '${_quantity(row.toBuy)} ${row.unit}',
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final end = _monday.add(const Duration(days: 6));
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('План на неделю'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Меню'),
              Tab(text: 'Покупки'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(child: Text('Ошибка загрузки: $_error'))
            : TabBarView(
                children: [
                  Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Предыдущая неделя',
                            onPressed: () => _changeWeek(-1),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Text(
                            '${_monday.day}.${_monday.month}–${end.day}.${end.month}.${end.year}',
                          ),
                          IconButton(
                            tooltip: 'Следующая неделя',
                            onPressed: () => _changeWeek(1),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          TextButton.icon(
                            onPressed: _configureMeals,
                            icon: const Icon(Icons.tune),
                            label: const Text('Кто какие приёмы пищи ест'),
                          ),
                          TextButton.icon(
                            onPressed: _fillWeek,
                            icon: const Icon(Icons.auto_awesome),
                            label: const Text('Заполнить пустые приёмы пищи'),
                          ),
                        ],
                      ),
                      Expanded(
                        child: ListView.builder(
                          itemCount: 7,
                          itemBuilder: (context, day) {
                            final date = _monday.add(Duration(days: day));
                            return Card(
                              child: Column(
                                children: [
                                  ListTile(
                                    title: Text(
                                      '${_weekday(day)}, ${date.day}.${date.month}',
                                    ),
                                  ),
                                  _dayBalance(day),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        left: 8,
                                        bottom: 6,
                                      ),
                                      child: TextButton.icon(
                                        onPressed: () =>
                                            _balanceDayWithRecipeReplacement(
                                              day,
                                            ),
                                        icon: const Icon(Icons.balance),
                                        label: const Text(
                                          'Сбалансировать день',
                                        ),
                                      ),
                                    ),
                                  ),
                                  for (final meal in MealTime.values)
                                    _mealTile(day, meal),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  _shopping(),
                ],
              ),
      ),
    );
  }

  String _weekday(int day) => const [
    'Понедельник',
    'Вторник',
    'Среда',
    'Четверг',
    'Пятница',
    'Суббота',
    'Воскресенье',
  ][day];
}
