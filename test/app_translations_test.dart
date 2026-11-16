import 'dart:convert';

import 'package:family_meal_ai/localization/app_locale_controller.dart';
import 'package:family_meal_ai/localization/app_translations.dart';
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
