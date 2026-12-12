import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:family_meal_ai/theme/app_theme.dart';

void main() {
  testWidgets('brand dialogs keep readable contrast', (tester) async {
    late ThemeData darkTheme;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) {
            darkTheme = AppTheme.brandDark(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(darkTheme.dialogTheme.backgroundColor, BrandColors.emeraldLight);
    expect(
      darkTheme.dialogTheme.titleTextStyle?.color,
      BrandColors.champagneLight,
    );
    expect(
      darkTheme.dialogTheme.contentTextStyle?.color,
      BrandColors.mutedOnDark,
    );
  });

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
