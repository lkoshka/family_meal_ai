import 'dart:convert';

import 'package:drift/native.dart';
import 'package:family_meal_ai/database/app_database.dart';
import 'package:family_meal_ai/localization/app_locale_controller.dart';
import 'package:family_meal_ai/localization/app_translations.dart';
import 'package:family_meal_ai/services/food_product_seeder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await AppTranslations.instance.load();
  });

  test('all bundled recipe copy is available in English and Hebrew', () async {
    final decoded = jsonDecode(
      await rootBundle.loadString('assets/data/recipe_catalog.json'),
    ) as List<dynamic>;

    for (final value in decoded) {
      final recipe = Map<String, dynamic>.from(value as Map);
      for (final field in const ['name', 'description', 'instructions']) {
        final source = (recipe[field] as String).trim();
        expect(
          AppTranslations.instance.translate(source, const Locale('en')),
          isNot(source),
          reason: 'Missing English $field for ${recipe['name']}',
        );
        expect(
          AppTranslations.instance.translate(source, const Locale('he')),
          isNot(source),
          reason: 'Missing Hebrew $field for ${recipe['name']}',
        );
      }
    }
  });

  test('unknown device languages fall back to Russian', () {
    expect(
      AppLocaleController.resolve(
        const Locale('fr'),
        AppLocaleController.supportedLocales,
      ),
      const Locale('ru'),
    );
  });

  test('Hebrew food queries find bundled USDA products offline', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    await FoodProductSeeder.seedIfNeeded(database);
    await FoodProductSeeder.seedIfNeeded(
      database,
      manifestAsset: 'assets/data/usda_catalog_manifest.json',
      productsAsset: 'assets/data/usda_food_products.json',
    );

    const hebrew = Locale('he');
    const products = {
      'אבוקדו': '171705',
      'ביצה': '171287',
      'ביצים': '748967',
      'יוגורט טבעי': '171284',
      'מלפפון': '168409',
      'שיבולת שועל': '2346396',
      'טחינה גולמית': '168604',
    };
    final translations = AppTranslations.instance;
    for (final product in products.entries) {
      final query = translations.canonicalFoodQuery(product.key, hebrew);
      final matches = await database.searchFoodProducts(query);
      expect(matches, isNotEmpty, reason: product.key);
      expect(matches.first.sourceId, product.value, reason: product.key);
      expect(
        translations.localizedFoodName(
          name: matches.first.name,
          locale: hebrew,
        ),
        product.key,
      );
    }

    final chicken = translations.canonicalFoodQuery('חזה עוף', hebrew);
    final matches = await database.searchFoodProducts(chicken);
    expect(matches.first.sourceId, '2646170');

    final yogurt = await database.getFoodProductsByExactNames(
      translations.matchingHebrewFoodNames('יוגורט'),
    );
    expect(yogurt.map((item) => item.sourceId), contains('171284'));
    final cheeses = await database.getFoodProductsByExactNames(
      translations.matchingHebrewFoodNames('גבינת'),
    );
    expect(
      cheeses.map((item) => item.sourceId),
      containsAll(['173420', '170845', '328637']),
    );
    final avocado = await database.searchFoodProducts(
      'avocado',
      restrictToNames: translations.hebrewFoodNames,
    );
    expect(avocado.first.sourceId, '171705');
  });

  test('profile and weight progress copy is localized', () {
    expect(
      AppTranslations.instance.translate(
        'Редактировать профиль',
        const Locale('en'),
      ),
      'Edit profile',
    );
    expect(
      AppTranslations.instance.translate('Прогресс веса', const Locale('he')),
      'התקדמות במשקל',
    );
    expect(
      AppTranslations.instance.translate(
        '−1.5 кг с первой записи',
        const Locale('en'),
      ),
      '−1.5 kg since the first entry',
    );
    expect(
      AppTranslations.instance.translate('Введите имя', const Locale('en')),
      'Enter a name',
    );
  });

  testWidgets('Hebrew locale uses right-to-left layout', (tester) async {
    late TextDirection direction;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('he'),
        supportedLocales: AppLocaleController.supportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) {
            direction = Directionality.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(direction, TextDirection.rtl);
  });
}
