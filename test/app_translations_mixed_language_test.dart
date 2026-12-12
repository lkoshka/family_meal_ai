import 'package:family_meal_ai/localization/app_translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await AppTranslations.instance.load();
  });

  test('translates recipe instructions despite different line endings', () {
    const canonical =
        '1. Грибы нарежьте и обжарьте на масле.\n'
        '2. Залейте грибы взбитыми яйцами и доведите до готовности.\n'
        '3. Авокадо нарежьте и добавьте перед подачей.';

    final windowsSource = canonical.replaceAll('\n', '\r\n');
    final canonicalTranslation = AppTranslations.instance.translate(
      canonical,
      const Locale('he'),
    );
    final translated = AppTranslations.instance.translate(
      windowsSource,
      const Locale('he'),
    );

    expect(translated, canonicalTranslation);
    expect(RegExp(r'[\u0590-\u05FF]').hasMatch(translated), isTrue);
    expect(RegExp(r'[А-Яа-яЁё]').hasMatch(translated), isFalse);
  });

  test('uses a complete Hebrew translation for shopping and pantry', () {
    expect(
      AppTranslations.instance.translate(
        'Покупки и запасы',
        const Locale('he'),
      ),
      'קניות ומלאי',
    );
    expect(
      AppTranslations.instance.translate(
        'Что есть дома и что нужно купить',
        const Locale('he'),
      ),
      'מה יש בבית ומה צריך לקנות',
    );
  });
}
