import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:family_meal_ai/theme/app_theme.dart';

void main() {
  testWidgets('phone layout uses an unobtrusive overlay scrollbar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: BrandedSingleChildScrollView(
            child: SizedBox(height: 1200, child: Text('Содержимое')),
          ),
        ),
      ),
    );

    final scrollbar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(scrollbar.thumbVisibility, isFalse);
    expect(scrollbar.trackVisibility, isFalse);
    expect(scrollbar.interactive, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop layout keeps the visible branded scrollbar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: BrandedSingleChildScrollView(
            child: SizedBox(height: 1200, child: Text('Содержимое')),
          ),
        ),
      ),
    );

    final scrollbar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(scrollbar.thumbVisibility, isTrue);
    expect(scrollbar.trackVisibility, isTrue);
    expect(scrollbar.interactive, isTrue);
    expect(tester.takeException(), isNull);
  });
}
