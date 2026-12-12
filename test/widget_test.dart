import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:family_meal_ai/database/app_database.dart';
import 'package:family_meal_ai/main.dart';

void main() {
  testWidgets('Family Meal AI запускается', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final pathProviderChannel = const MethodChannel(
      'plugins.flutter.io/path_provider',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          switch (call.method) {
            case 'getTemporaryDirectory':
            case 'getApplicationDocumentsDirectory':
              return Directory.systemTemp.path;
            default:
              return null;
          }
        });

    final database = (await tester.runAsync(() async => AppDatabase()))!;

    try {
      await tester.pumpWidget(const FamilyMealAI());

      expect(find.byKey(const Key('family-meal-logo')), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(database.close);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, null);
    }
  });
}
