import 'dart:convert';

import 'ingredient_quantity_formatter.dart';

enum MealTime {
  breakfast,
  lunch,
  dinner,
  snack;

  static const dailyOrder = [breakfast, lunch, snack, dinner];
}

extension MealTimeTitle on MealTime {
  String get title => switch (this) {
    MealTime.breakfast => 'Завтрак',
    MealTime.lunch => 'Обед',
    MealTime.dinner => 'Ужин',
    MealTime.snack => 'Перекус',
  };
}

class PersonalMealAddition {
  const PersonalMealAddition({required this.name, required this.grams});

  final String name;
  final double grams;

  Map<String, dynamic> toJson() => {'name': name, 'grams': grams};

  factory PersonalMealAddition.fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final grams = json['grams'];
    if (name is! String ||
        name.trim().isEmpty ||
        grams is! num ||
        !grams.isFinite ||
        grams <= 0) {
      throw const FormatException('Invalid personal meal addition.');
    }
    return PersonalMealAddition(name: name, grams: grams.toDouble());
  }
}

class WeeklyMealEntry {
  static const omitIngredient = '__omit_for_member__';

  WeeklyMealEntry({
    required this.day,
    required this.meal,
    required this.recipeId,
    required this.portions,
    Map<String, String>? replacements,
    Map<int, Map<String, String>>? memberReplacements,
    Map<int, List<PersonalMealAddition>>? memberAdditions,
  }) : replacements = replacements ?? {},
       memberReplacements = memberReplacements ?? {},
       memberAdditions = memberAdditions ?? {};

  final int day;
  final MealTime meal;
  final int recipeId;
  final Map<int, double> portions;
  final Map<String, String> replacements;

  /// A per-person override. An empty value restores the original ingredient
  /// even when an older saved plan contained a whole-family replacement.
  final Map<int, Map<String, String>> memberReplacements;
  final Map<int, List<PersonalMealAddition>> memberAdditions;

  String? replacementFor(int memberId, String ingredientName) {
    final person = memberReplacements[memberId];
    if (person != null && person.containsKey(ingredientName)) {
      final choice = person[ingredientName]!;
      return choice.isEmpty ? null : choice;
    }
    return replacements[ingredientName];
  }

  bool omittedFor(int memberId, String ingredientName) =>
      memberReplacements[memberId]?[ingredientName] == omitIngredient;

  double get totalPortions => portions.values.fold(0, (a, b) => a + b);

  Map<String, dynamic> toJson() => {
    'day': day,
    'meal': meal.name,
    'recipeId': recipeId,
    'portions': {for (final e in portions.entries) '${e.key}': e.value},
    'replacements': replacements,
    'memberReplacements': {
      for (final person in memberReplacements.entries)
        '${person.key}': person.value,
    },
    'memberAdditions': {
      for (final person in memberAdditions.entries)
        '${person.key}': person.value.map((item) => item.toJson()).toList(),
    },
  };

  factory WeeklyMealEntry.fromJson(Map<String, dynamic> json) {
    final day = json['day'];
    final recipeId = json['recipeId'];
    final meal = json['meal'];
    if (day is! int || day < 0 || day > 6 || recipeId is! int) {
      throw const FormatException('Invalid weekly meal entry.');
    }
    final mealTime = MealTime.values.where((item) => item.name == meal);
    if (mealTime.isEmpty) throw const FormatException('Invalid meal time.');
    final portions = <int, double>{};
    for (final item in (json['portions'] as Map).entries) {
      final id = int.tryParse('${item.key}');
      final value = item.value;
      if (id == null || value is! num || !value.isFinite || value < 0) {
        throw const FormatException('Invalid meal portion.');
      }
      portions[id] = value.toDouble();
    }
    return WeeklyMealEntry(
      day: day,
      meal: mealTime.first,
      recipeId: recipeId,
      portions: portions,
      replacements: (json['replacements'] as Map? ?? {}).map(
        (key, value) => MapEntry('$key', '$value'),
      ),
      memberReplacements: <int, Map<String, String>>{
        for (final person in (json['memberReplacements'] as Map? ?? {}).entries)
          int.parse('${person.key}'): (person.value as Map).map<String, String>(
            (key, value) => MapEntry('$key', '$value'),
          ),
      },
      memberAdditions: <int, List<PersonalMealAddition>>{
        for (final person in (json['memberAdditions'] as Map? ?? {}).entries)
          int.parse('${person.key}'): (person.value as List)
              .map(
                (item) => PersonalMealAddition.fromJson(
                  Map<String, dynamic>.from(item as Map),
                ),
              )
              .toList(),
      },
    );
  }
}

class WeeklyMealPlan {
  WeeklyMealPlan({required this.monday, List<WeeklyMealEntry>? entries})
    : entries = entries ?? [];

  final DateTime monday;
  final List<WeeklyMealEntry> entries;

  static DateTime weekStart(
    DateTime date, {
    int firstWeekday = DateTime.monday,
  }) {
    final offset = (date.weekday - firstWeekday) % 7;
    return DateTime(date.year, date.month, date.day - offset);
  }

  factory WeeklyMealPlan.fromMondayWeeks(
    DateTime sunday, {
    String? previousWeek,
    String? followingWeek,
  }) {
    final previousMonday = DateTime(sunday.year, sunday.month, sunday.day - 6);
    final followingMonday = DateTime(sunday.year, sunday.month, sunday.day + 1);
    final previousEntries = previousWeek == null
        ? const <WeeklyMealEntry>[]
        : WeeklyMealPlan.decode(previousWeek, previousMonday).entries;
    final followingEntries = followingWeek == null
        ? const <WeeklyMealEntry>[]
        : WeeklyMealPlan.decode(followingWeek, followingMonday).entries;
    return WeeklyMealPlan(
      monday: sunday,
      entries: [
        for (final entry in previousEntries)
          if (entry.day == 6)
            WeeklyMealEntry.fromJson({...entry.toJson(), 'day': 0}),
        for (final entry in followingEntries)
          if (entry.day < 6)
            WeeklyMealEntry.fromJson({...entry.toJson(), 'day': entry.day + 1}),
      ],
    );
  }

  static String storageKey(int familyId, DateTime monday) =>
      'weekly_meal_plan_v1_${familyId}_${monday.year}-${monday.month}-${monday.day}';

  String encode() => jsonEncode({
    'monday': monday.toIso8601String(),
    'entries': entries.map((entry) => entry.toJson()).toList(),
  });

  factory WeeklyMealPlan.decode(String value, DateTime expectedMonday) {
    final json = jsonDecode(value) as Map<String, dynamic>;
    final date = DateTime.parse(json['monday'] as String);
    if (date != expectedMonday) {
      throw const FormatException('Weekly plan date mismatch.');
    }
    final entries = (json['entries'] as List)
        .map(
          (item) =>
              WeeklyMealEntry.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
    if (entries
            .map((entry) => '${entry.day}:${entry.meal.name}')
            .toSet()
            .length !=
        entries.length) {
      throw const FormatException('Duplicate meal slot.');
    }
    return WeeklyMealPlan(monday: date, entries: entries);
  }
}

class PlannedIngredient {
  const PlannedIngredient({
    required this.name,
    required this.amount,
    required this.unit,
    required this.recipeServings,
    this.weightGrams,
    this.caloriesPer100g,
    this.proteinPer100g,
    this.fatPer100g,
    this.carbsPer100g,
  });

  final String name;
  final double amount;
  final String unit;
  final int recipeServings;
  final double? weightGrams;
  final double? caloriesPer100g;
  final double? proteinPer100g;
  final double? fatPer100g;
  final double? carbsPer100g;

  double? get grams =>
      weightGrams ??
      switch (unit) {
        'г' => amount,
        'кг' => amount * 1000,
        _ => null,
      };
}

class PantryStock {
  const PantryStock(this.name, this.grams);
  final String name;
  final double? grams;
}

class ShoppingLine {
  const ShoppingLine({
    required this.name,
    required this.required,
    required this.available,
    required this.toBuy,
    required this.unit,
    required this.stockVerified,
  });

  final String name;
  final double required;
  final double available;
  final double toBuy;
  final String unit;
  final bool stockVerified;
}

class MealNutrition {
  const MealNutrition(this.calories, this.protein, this.fat, this.carbs);
  final double calories;
  final double protein;
  final double fat;
  final double carbs;
}

/// Aggregates the exact recipe quantities and presents countable products in
/// pieces, liquids in millilitres, and the remaining products in grams.
class WeeklyShoppingCalculator {
  static String normalize(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static List<ShoppingLine> calculate({
    required List<WeeklyMealEntry> entries,
    required Map<int, List<PlannedIngredient>> ingredients,
    required List<PantryStock> pantry,
    required Map<String, PlannedIngredient> replacementIngredients,
  }) {
    final needed = <String, double>{};
    final display = <String, String>{};
    for (final entry in entries) {
      if (entry.totalPortions <= 0) continue;
      for (final person in entry.portions.entries) {
        if (!person.value.isFinite || person.value <= 0) {
          continue;
        }
        for (final ingredient
            in ingredients[entry.recipeId] ?? <PlannedIngredient>[]) {
          if (ingredient.recipeServings <= 0) continue;
          final grams = ingredient.grams;
          final replacementName = grams == null
              ? null
              : entry.replacementFor(person.key, ingredient.name);
          if (replacementName == WeeklyMealEntry.omitIngredient) {
            continue;
          }
          final replacement = replacementName == null
              ? null
              : replacementIngredients[normalize(replacementName)];
          // An unknown replacement cannot silently change the shopping list.
          final selected = replacement ?? ingredient;
          final multiplier = person.value / ingredient.recipeServings;
          final quantity = IngredientQuantityFormatter.format(
            name: selected.name,
            amount: ingredient.amount,
            unit: ingredient.unit,
            weightGrams: grams,
            multiplier: multiplier,
          );
          final amount = quantity.amount;
          if (!amount.isFinite || amount <= 0) continue;
          final unit = quantity.unit;
          final key = '${normalize(selected.name)}|$unit';
          needed.update(key, (value) => value + amount, ifAbsent: () => amount);
          display[key] = selected.name;
        }
        for (final addition
            in entry.memberAdditions[person.key] ??
                const <PersonalMealAddition>[]) {
          final quantity = IngredientQuantityFormatter.format(
            name: addition.name,
            amount: addition.grams,
            unit: 'г',
            weightGrams: addition.grams,
            multiplier: 1,
          );
          final key = '${normalize(addition.name)}|${quantity.unit}';
          needed.update(
            key,
            (value) => value + quantity.amount,
            ifAbsent: () => quantity.amount,
          );
          display[key] = addition.name;
        }
      }
    }
    final available = <String, double>{};
    final unmeasured = <String>{};
    for (final stock in pantry) {
      final key = normalize(stock.name);
      if (stock.grams == null || !stock.grams!.isFinite || stock.grams! < 0) {
        unmeasured.add(key);
      } else {
        available.update(
          key,
          (value) => value + stock.grams!,
          ifAbsent: () => stock.grams!,
        );
      }
    }
    final lines = <ShoppingLine>[];
    for (final item in needed.entries) {
      final boundary = item.key.lastIndexOf('|');
      final normalizedName = item.key.substring(0, boundary);
      final unit = item.key.substring(boundary + 1);
      final required = unit == 'шт.' ? item.value.ceilToDouble() : item.value;
      final inStock = unit == 'г' ? available[normalizedName] ?? 0.0 : 0.0;
      final buy = required - inStock;
      lines.add(
        ShoppingLine(
          name: display[item.key]!,
          required: required,
          available: inStock,
          toBuy: buy > 0 ? buy : 0,
          unit: unit,
          stockVerified: unit == 'г' && !unmeasured.contains(normalizedName),
        ),
      );
    }
    lines.sort((a, b) => normalize(a.name).compareTo(normalize(b.name)));
    return lines;
  }

  static MealNutrition? nutrition({
    required WeeklyMealEntry entry,
    required List<PlannedIngredient> ingredients,
    required Map<String, PlannedIngredient> replacements,
    int? memberId,
  }) {
    var calories = 0.0, protein = 0.0, fat = 0.0, carbs = 0.0;
    for (final person in entry.portions.entries) {
      if (memberId != null && memberId != person.key) {
        continue;
      }
      if (person.value == 0) {
        continue;
      }
      if (!person.value.isFinite || person.value < 0) {
        return null;
      }
      for (final ingredient in ingredients) {
        final replacementName = entry.replacementFor(
          person.key,
          ingredient.name,
        );
        if (replacementName == WeeklyMealEntry.omitIngredient) {
          continue;
        }
        final selected = replacementName == null
            ? ingredient
            : replacements[normalize(replacementName)];
        if (selected == null ||
            ingredient.grams == null ||
            selected.caloriesPer100g == null ||
            selected.proteinPer100g == null ||
            selected.fatPer100g == null ||
            selected.carbsPer100g == null ||
            ingredient.recipeServings <= 0) {
          return null;
        }
        final factor =
            ingredient.grams! * person.value / ingredient.recipeServings / 100;
        calories += selected.caloriesPer100g! * factor;
        protein += selected.proteinPer100g! * factor;
        fat += selected.fatPer100g! * factor;
        carbs += selected.carbsPer100g! * factor;
      }
      for (final addition
          in entry.memberAdditions[person.key] ??
              const <PersonalMealAddition>[]) {
        final selected = replacements[normalize(addition.name)];
        if (selected == null ||
            selected.caloriesPer100g == null ||
            selected.proteinPer100g == null ||
            selected.fatPer100g == null ||
            selected.carbsPer100g == null) {
          return null;
        }
        final factor = addition.grams / 100;
        calories += selected.caloriesPer100g! * factor;
        protein += selected.proteinPer100g! * factor;
        fat += selected.fatPer100g! * factor;
        carbs += selected.carbsPer100g! * factor;
      }
    }
    return MealNutrition(calories, protein, fat, carbs);
  }
}

/// Curated suggestions are options to review, never an allergy safety claim.
class IngredientSuggestions {
  static const alternatives = <String, List<String>>{
    'Картофель': ['Брокколи', 'Кабачок'],
    'Рис сухой': ['Брокколи', 'Кабачок'],
    'Паста сухая': ['Кабачок'],
    'Куриная грудка': ['Филе индейки', 'Тофу'],
    'Говядина': ['Тофу', 'Филе индейки'],
    'Сливочное масло': ['Оливковое масло'],
    'Сыр чеддер': ['Тофу'],
    'Шпинат': ['Брокколи'],
    'Томаты': ['Перец сладкий'],
    'Шампиньоны': ['Кабачок'],
    'Баклажан': ['Кабачок', 'Шампиньоны', 'Перец сладкий'],
    'Лосось': ['Филе белой рыбы'],
    'Креветки': ['Филе белой рыбы', 'Куриная грудка', 'Филе индейки', 'Тофу'],
    'Яйцо': ['Тофу'],
    'Натуральный йогурт': ['Тофу'],
  };
}
