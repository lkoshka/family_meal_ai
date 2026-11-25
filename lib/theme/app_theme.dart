import 'package:flutter/material.dart';

/// Approved Family Meal AI brand palette.
///
/// These tokens are separate from the existing screen colors so the visual
/// migration can happen one surface at a time without changing status, meal,
/// or chart colors elsewhere in the app.
abstract final class BrandColors {
  static const emerald = Color(0xFF012A1F);
  static const emeraldDeep = Color(0xFF011F18);
  static const emeraldLight = Color(0xFF0E4736);
  static const champagne = Color(0xFFF0C37A);
  static const champagneLight = Color(0xFFFDF0C8);
  static const ivory = Color(0xFFFBF7EF);
  static const ink = Color(0xFF17211C);
  static const mutedOnDark = Color(0xFFD7DFDA);
}

abstract final class AppColors {
  static const background = Color(0xFFFFFBF5);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF25231F);
  static const muted = Color(0xFF746E65);
  static const coral = Color(0xFFE76F51);
  static const coralDark = Color(0xFFB94E36);
  static const coralSoft = Color(0xFFFFE2D7);
  static const sage = Color(0xFF6F8F72);
  static const sageSoft = Color(0xFFE4EFE3);
  static const honey = Color(0xFFF2B84B);
  static const honeySoft = Color(0xFFFFF0C9);
  static const line = Color(0xFFECE4D9);
}

abstract final class AppTheme {
  static ThemeData brandDark(BuildContext context) {
    final base = Theme.of(context);
    final scheme = base.colorScheme.copyWith(
      primary: BrandColors.champagne,
      onPrimary: BrandColors.emeraldDeep,
      primaryContainer: BrandColors.emeraldLight,
      onPrimaryContainer: BrandColors.champagneLight,
      secondary: BrandColors.champagne,
      onSecondary: BrandColors.emeraldDeep,
      surface: BrandColors.emeraldLight,
      onSurface: BrandColors.champagneLight,
      onSurfaceVariant: BrandColors.mutedOnDark,
      outline: BrandColors.champagne,
      outlineVariant: const Color(0xFF3F6B5D),
    );

    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(17),
      borderSide: BorderSide(
        color: BrandColors.champagne.withValues(alpha: .52),
      ),
    );

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: BrandColors.emeraldDeep,
      textTheme: base.textTheme.apply(
        bodyColor: BrandColors.champagneLight,
        displayColor: BrandColors.champagneLight,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: BrandColors.emeraldDeep,
        foregroundColor: BrandColors.champagneLight,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: BrandColors.champagneLight,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: BrandColors.emeraldLight.withValues(alpha: .82),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: BrandColors.champagne.withValues(alpha: .36)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: BrandColors.emeraldLight,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          color: BrandColors.champagneLight,
          fontSize: 21,
          fontWeight: FontWeight.w800,
        ),
        contentTextStyle: const TextStyle(
          color: BrandColors.mutedOnDark,
          fontSize: 16,
          height: 1.4,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: BrandColors.champagne.withValues(alpha: .45)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: .08),
        labelStyle: const TextStyle(color: BrandColors.mutedOnDark),
        hintStyle: TextStyle(
          color: BrandColors.mutedOnDark.withValues(alpha: .72),
        ),
        prefixIconColor: BrandColors.champagne,
        suffixIconColor: BrandColors.champagne,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        border: fieldBorder,
        enabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(
          borderSide: const BorderSide(
            color: BrandColors.champagne,
            width: 1.6,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: BrandColors.champagne,
          foregroundColor: BrandColors.emeraldDeep,
          disabledBackgroundColor: BrandColors.champagne.withValues(alpha: .3),
          disabledForegroundColor: BrandColors.emeraldDeep.withValues(
            alpha: .55,
          ),
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: BrandColors.champagneLight,
          side: BorderSide(color: BrandColors.champagne.withValues(alpha: .58)),
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: BrandColors.champagne),
      ),
      iconTheme: const IconThemeData(color: BrandColors.champagne),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: BrandColors.champagne,
        selectionHandleColor: BrandColors.champagne,
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: BrandColors.champagne,
        textColor: BrandColors.champagneLight,
      ),
      radioTheme: const RadioThemeData(
        fillColor: WidgetStatePropertyAll(BrandColors.champagne),
      ),
      checkboxTheme: const CheckboxThemeData(
        fillColor: WidgetStatePropertyAll(BrandColors.champagne),
        checkColor: WidgetStatePropertyAll(BrandColors.emeraldDeep),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: BrandColors.champagne,
        linearTrackColor: Color(0xFF174C3D),
      ),
      dividerTheme: DividerThemeData(
        color: BrandColors.champagne.withValues(alpha: .22),
      ),
    );
  }

  static ThemeData get light {
    const scheme = ColorScheme.light(
      primary: AppColors.coral,
      onPrimary: Colors.white,
      primaryContainer: AppColors.coralSoft,
      onPrimaryContainer: AppColors.coralDark,
      secondary: AppColors.sage,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.sageSoft,
      onSecondaryContainer: Color(0xFF29452D),
      tertiary: AppColors.honey,
      tertiaryContainer: AppColors.honeySoft,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.muted,
      outline: Color(0xFFCFC4B8),
      outlineVariant: AppColors.line,
      error: Color(0xFFBA1A1A),
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      visualDensity: VisualDensity.standard,
    );

    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        headlineLarge: const TextStyle(
          color: AppColors.ink,
          fontSize: 34,
          height: 1.08,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.1,
        ),
        headlineMedium: const TextStyle(
          color: AppColors.ink,
          fontSize: 28,
          height: 1.12,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.7,
        ),
        titleLarge: const TextStyle(
          color: AppColors.ink,
          fontSize: 21,
          height: 1.2,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: const TextStyle(
          color: AppColors.ink,
          fontSize: 17,
          height: 1.25,
          fontWeight: FontWeight.w700,
        ),
        bodyLarge: const TextStyle(
          color: AppColors.ink,
          fontSize: 16,
          height: 1.45,
        ),
        bodyMedium: const TextStyle(
          color: AppColors.ink,
          fontSize: 14,
          height: 1.4,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          side: const BorderSide(color: AppColors.line),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: AppColors.line),
        ),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: AppColors.coralSoft,
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.coralDark,
        unselectedLabelColor: AppColors.muted,
        indicatorColor: AppColors.coral,
        dividerColor: AppColors.line,
        labelStyle: TextStyle(fontWeight: FontWeight.w800),
      ),
    );
  }
}

class BrandedPageBackground extends StatelessWidget {
  const BrandedPageBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [BrandColors.emerald, BrandColors.emeraldDeep],
        ),
      ),
      child: child,
    );
  }
}

abstract final class AppBreakpoints {
  static const double phone = 600;
  static const double persistentScrollbar = 700;

  static bool isPhone(BuildContext context) =>
      MediaQuery.sizeOf(context).width < phone;

  static bool showsPersistentScrollbar(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= persistentScrollbar;
}

class BrandedSingleChildScrollView extends StatefulWidget {
  const BrandedSingleChildScrollView({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  State<BrandedSingleChildScrollView> createState() =>
      _BrandedSingleChildScrollViewState();
}

class _BrandedSingleChildScrollViewState
    extends State<BrandedSingleChildScrollView> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final persistent = AppBreakpoints.showsPersistentScrollbar(context);
    return ScrollbarTheme(
      data: ScrollbarTheme.of(context).copyWith(
        thumbColor: const WidgetStatePropertyAll(BrandColors.champagne),
        trackColor: const WidgetStatePropertyAll(Color(0xFF174C3D)),
        trackBorderColor: WidgetStatePropertyAll(
          BrandColors.champagne.withValues(alpha: .38),
        ),
        thickness: WidgetStatePropertyAll(persistent ? 10 : 5),
        radius: const Radius.circular(12),
      ),
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: persistent,
        trackVisibility: persistent,
        interactive: persistent,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: SingleChildScrollView(
            controller: _controller,
            padding: widget.padding,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class BrandedScrollView extends StatefulWidget {
  const BrandedScrollView({super.key, required this.builder});

  final Widget Function(BuildContext context, ScrollController controller)
  builder;

  @override
  State<BrandedScrollView> createState() => _BrandedScrollViewState();
}

class _BrandedScrollViewState extends State<BrandedScrollView> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final persistent = AppBreakpoints.showsPersistentScrollbar(context);
    return ScrollbarTheme(
      data: ScrollbarTheme.of(context).copyWith(
        thumbColor: const WidgetStatePropertyAll(BrandColors.champagne),
        trackColor: const WidgetStatePropertyAll(Color(0xFF174C3D)),
        trackBorderColor: WidgetStatePropertyAll(
          BrandColors.champagne.withValues(alpha: .38),
        ),
        thickness: WidgetStatePropertyAll(persistent ? 10 : 5),
        radius: const Radius.circular(12),
      ),
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: persistent,
        trackVisibility: persistent,
        interactive: persistent,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: widget.builder(context, _controller),
        ),
      ),
    );
  }
}

class ResponsivePage extends StatelessWidget {
  const ResponsivePage({
    super.key,
    required this.child,
    this.maxWidth = 1040,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final resolvedPadding =
        padding ??
        (AppBreakpoints.isPhone(context)
            ? const EdgeInsets.fromLTRB(14, 10, 14, 24)
            : const EdgeInsets.fromLTRB(18, 12, 18, 28));
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: resolvedPadding, child: child),
      ),
    );
  }
}
