import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../services/family_meal_compatibility_service.dart';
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
            ? _portionFor(member, recipe, share)
            : 0,
    };
  }

  double _portionFor(FamilyMember member, Recipe recipe, double share) {
    if (recipe.caloriesPerServing <= 0) return 1;
    try {
      final calories = NutritionCalculator.calculate(member).calories;
      final suggested =
          (calories * share / recipe.caloriesPerServing * 2).round() / 2;
      return suggested.clamp(0.5, 6).toDouble();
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

  void _replaceEntry(WeeklyMealEntry entry) {
    setState(() {
      _plan!.entries.removeWhere(
        (item) => item.day == entry.day && item.meal == entry.meal,
      );
      _plan!.entries.add(entry);
    });
    _save();
  }

  Future<void> _choose(int day, MealTime meal) async {
    final query = TextEditingController();
    final selected = await showDialog<Recipe>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          final options =
              _recipes.values
                  .where(
                    (recipe) => recipe.name.toLowerCase().contains(
                      query.text.trim().toLowerCase(),
                    ),
                  )
                  .toList()
                ..sort((a, b) => a.name.compareTo(b.name));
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
                        final result = _compatibility(recipe);
                        final blocked =
                            result.level == MealCompatibilityLevel.incompatible;
                        return ListTile(
                          title: Text(recipe.name),
                          subtitle: Text(
                            blocked
                                ? 'Есть противопоказание или аллергия — рецепт недоступен'
                                : result.level ==
                                      MealCompatibilityLevel.needsAdaptation
                                ? 'Требуется адаптация — проверьте ингредиенты'
                                : '${recipe.prepMinutes ?? '?'} мин · ${recipe.caloriesPerServing.round()} ккал/порция',
                          ),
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
      ),
    );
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
          final selected = SmartWeeklyMenuSelector.choose(
            meal: meal,
            candidates: candidates,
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
                  'Например, если человек не завтракает, его порция утром '
                  'будет равна нулю.',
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
          portions[member.id] = _portionFor(member, recipe, share);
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
        ),
      );
    }
    setState(() {
      _mealSchedule = schedule;
      _plan!.entries
        ..clear()
        ..addAll(updated);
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
    final nutrition = WeeklyShoppingCalculator.nutrition(
      entry: entry,
      ingredients: _forRecipe(recipe.id),
      replacements: _ingredientNutrition,
    );
    return ExpansionTile(
      key: ValueKey('$day-${meal.name}-${recipe.id}'),
      title: Text('${meal.title}: ${recipe.name}'),
      subtitle: Text(
        result.level == MealCompatibilityLevel.compatible
            ? '${_quantity(entry.totalPortions)} порций · ${recipe.prepMinutes ?? '?'} мин'
            : 'Проверьте ограничения каждого участника',
      ),
      children: [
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
                  : '${_quantity(entry.portions[member.id] ?? 0)} порций'
                        '${_memberNutritionLabel(entry, recipe, member.id)}',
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
                      ),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Больше',
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    final portions = {...entry.portions};
                    portions[member.id] = (portions[member.id] ?? 0) + 0.5;
                    _replaceEntry(
                      WeeklyMealEntry(
                        day: day,
                        meal: meal,
                        recipeId: recipe.id,
                        portions: portions,
                        replacements: {...entry.replacements},
                        memberReplacements: _copyMemberReplacements(entry),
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
              if (IngredientSuggestions.alternatives.containsKey(
                ingredient.name,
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
    );
  }

  Widget _replacementMenu(
    WeeklyMealEntry entry,
    RecipeIngredient ingredient,
    FamilyMember member,
  ) {
    if (_planned(ingredient, 1).grams == null) return const SizedBox.shrink();
    final candidates = IngredientSuggestions.alternatives[ingredient.name]!
        .where(
          (name) =>
              _ingredientNutrition.containsKey(
                WeeklyShoppingCalculator.normalize(name),
              ) &&
              !_conflictsWithMember(name, member),
        )
        .toList();
    final current = entry.replacementFor(member.id, ingredient.name);
    if (candidates.isEmpty && current == null) {
      return const SizedBox.shrink();
    }
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 32, right: 16),
      title: Text(
        '${member.name}: ${ingredient.name} → ${current ?? 'без замены'}',
      ),
      subtitle: const Text(
        'Количество по весу 1:1. Проверьте аллергию, '
        'диету и приготовление перед подтверждением.',
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'Предложить замену',
        onSelected: (value) {
          final memberReplacements = _copyMemberReplacements(entry);
          (memberReplacements[member.id] ??= {})[ingredient.name] = value;
          _replaceEntry(
            WeeklyMealEntry(
              day: entry.day,
              meal: entry.meal,
              recipeId: entry.recipeId,
              portions: {...entry.portions},
              replacements: {...entry.replacements},
              memberReplacements: memberReplacements,
            ),
          );
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: '', child: Text('Без замены')),
          for (final name in candidates)
            PopupMenuItem(value: name, child: Text(name)),
        ],
      ),
    );
  }

  bool _conflictsWithMember(String candidate, FamilyMember member) {
    final name = WeeklyShoppingCalculator.normalize(candidate);
    final related = <String>[
      name,
      if (name == 'тофу') 'соев',
      if (name.contains('сыр') || name.contains('йогурт')) 'молок',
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
        RegExp(r'сыр|яйц|молок|йогурт|индейк|курин|говядин|рыб|лосос')
            .hasMatch(name)) {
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
            'Список рассчитан на выбранные порции за 7 дней. '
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
