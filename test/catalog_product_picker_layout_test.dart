import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:family_meal_ai/database/app_database.dart';
import 'package:family_meal_ai/localization/app_translations.dart';
import 'package:family_meal_ai/widgets/catalog_product_picker.dart';

void main() {
  testWidgets('suggestions fit inside the add product dialog', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final controller = TextEditingController();
    await database.addFoodProduct(
      name: 'Яблоко',
      nameEn: 'Apple',
      state: 'raw',
      category: 'Фрукты',
      source: 'test',
      caloriesPer100g: 52,
      proteinPer100g: 0.3,
      fatPer100g: 0.2,
      carbsPer100g: 14,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  insetPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 24,
                  ),
                  title: const Text('Добавить продукт'),
                  content: SizedBox(
                    width: double.maxFinite,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CatalogProductPicker(
                            database: database,
                            catalogReady: Future<void>.value(),
                            controller: controller,
                          ),
                          const TextField(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'яб');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Яблоко'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await database.close();
  });

  testWidgets('Hebrew input shows Hebrew suggestions in the default locale', (
    tester,
  ) async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final controller = TextEditingController();
    await tester.runAsync(() async {
      await AppTranslations.instance.load();
      await database.addFoodProduct(
        name: 'Йогурт, натуральный, из цельного молока (USDA 171284)',
        nameEn: 'Yogurt, plain, whole milk',
        state: 'unspecified',
        category: 'Молочные и яичные продукты',
        source: 'usda_sr_legacy',
        sourceId: '171284',
        caloriesPer100g: 61,
        proteinPer100g: 3.47,
        fatPer100g: 3.25,
        carbsPer100g: 4.66,
      );
    });
    addTearDown(controller.dispose);
    addTearDown(database.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CatalogProductPicker(
            database: database,
            catalogReady: Future<void>.value(),
            controller: controller,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'יוגורט');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('יוגורט טבעי'), findsOneWidget);
    await tester.tap(find.text('יוגורט טבעי'));
    expect(controller.text, 'יוגורט טבעי');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
