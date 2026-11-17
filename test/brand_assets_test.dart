import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('approved brand assets are bundled', () async {
    final logo = await rootBundle.load('assets/branding/family_meal_logo.png');
    final icon = await rootBundle.load('assets/branding/family_meal_icon.png');

    expect(logo.lengthInBytes, greaterThan(0));
    expect(icon.lengthInBytes, greaterThan(0));
  });
}
