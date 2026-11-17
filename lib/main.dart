import 'package:family_meal_ai/localization/app_material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'database/app_database.dart';
import 'localization/app_locale_controller.dart';
import 'localization/language_menu_button.dart';
import 'screens/create_family_screen.dart';
import 'screens/family_summary_screen.dart';
import 'services/food_product_seeder.dart';
import 'services/offline_recipe_seeder.dart';
import 'services/recipe_seeder.dart';
import 'theme/app_theme.dart';
import 'widgets/brand_logo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppTranslations.instance.load();
  await AppLocaleController.instance.load();

  final database = AppDatabase();

  await FoodProductSeeder.seedIfNeeded(database);
  await RecipeSeeder.seedIfNeeded(database);
  await OfflineRecipeSeeder.seedIfNeeded(database);
  runApp(const FamilyMealAI());
}

class FamilyMealAI extends StatelessWidget {
  const FamilyMealAI({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppLocaleController.instance,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Family Meal AI',
        theme: AppTheme.light,
        locale: AppLocaleController.instance.locale,
        supportedLocales: AppLocaleController.supportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        localeResolutionCallback: (deviceLocale, supportedLocales) =>
            AppLocaleController.resolve(deviceLocale, supportedLocales),
        home: const WelcomeScreen(),
      ),
    );
  }
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final AppDatabase _database = AppDatabase();

  Family? _existingFamily;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadExistingFamily();
  }

  Future<void> _loadExistingFamily() async {
    try {
      final family = await _database.getFirstFamily();

      if (!mounted) {
        return;
      }

      setState(() {
        _existingFamily = family;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isLoading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось загрузить сохранённую семью: $e')),
      );
    }
  }

  void _createFamily() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const CreateFamilyScreen()),
    );
  }

  void _openExistingFamily() {
    final family = _existingFamily;

    if (family == null) {
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            FamilySummaryScreen(familyId: family.id, familyName: family.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BrandColors.emerald,
      body: Stack(
        children: [
          const PositionedDirectional(
            top: -210,
            end: -150,
            child: _BrandGlow(size: 520, opacity: 0.12),
          ),
          const PositionedDirectional(
            bottom: -250,
            start: -180,
            child: _BrandGlow(size: 600, opacity: 0.07),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 48, 22, 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 780;
                      final copy = _WelcomeCopy(
                        isLoading: _isLoading,
                        family: _existingFamily,
                        onContinue: _openExistingFamily,
                        onCreate: _createFamily,
                      );

                      if (!wide) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const BrandLogo(maxWidth: 430),
                            const SizedBox(height: 38),
                            copy,
                          ],
                        );
                      }

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            flex: 6,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const BrandLogo(maxWidth: 520),
                                const SizedBox(height: 28),
                                copy,
                              ],
                            ),
                          ),
                          const SizedBox(width: 72),
                          const Expanded(flex: 4, child: _BrandIconPanel()),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          const SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: EdgeInsets.all(14),
                child: _BrandedLanguageButton(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WelcomeCopy extends StatelessWidget {
  const _WelcomeCopy({
    required this.isLoading,
    required this.family,
    required this.onContinue,
    required this.onCreate,
  });

  final bool isLoading;
  final Family? family;
  final VoidCallback onContinue;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: BrandColors.champagne.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: BrandColors.champagne.withValues(alpha: 0.35),
            ),
          ),
          child: const Text(
            'УМНОЕ ПИТАНИЕ ДЛЯ СЕМЬИ',
            style: TextStyle(
              color: BrandColors.champagneLight,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
        ),
        const SizedBox(height: 22),
        Text(
          'Меню, которое подходит каждому.',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: BrandColors.champagneLight,
            fontSize: 36,
            height: 1.08,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Планируйте неделю, учитывайте цели и ограничения семьи, '
          'а список покупок соберётся автоматически.',
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: BrandColors.mutedOnDark, height: 1.55),
        ),
        const SizedBox(height: 22),
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _WelcomeTag(icon: Icons.calendar_month_rounded, text: '7 дней'),
            _WelcomeTag(
              icon: Icons.auto_awesome_rounded,
              text: 'Личные порции',
            ),
            _WelcomeTag(icon: Icons.shopping_bag_outlined, text: 'Покупки'),
          ],
        ),
        const SizedBox(height: 30),
        if (isLoading)
          const Center(
            child: CircularProgressIndicator(color: BrandColors.champagne),
          )
        else
          _WelcomeActions(
            family: family,
            onContinue: onContinue,
            onCreate: onCreate,
          ),
      ],
    );
  }
}

class _WelcomeActions extends StatelessWidget {
  const _WelcomeActions({
    required this.family,
    required this.onContinue,
    required this.onCreate,
  });

  final Family? family;
  final VoidCallback onContinue;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final openButton = family == null
        ? null
        : FilledButton.icon(
            onPressed: onContinue,
            style: FilledButton.styleFrom(
              backgroundColor: BrandColors.champagne,
              foregroundColor: BrandColors.emeraldDeep,
              side: const BorderSide(color: BrandColors.champagneLight),
            ),
            icon: const Icon(Icons.arrow_forward_rounded),
            label: Text('Открыть меню семьи «${family!.name}»'),
          );
    final createButton = OutlinedButton.icon(
      onPressed: onCreate,
      style: OutlinedButton.styleFrom(
        foregroundColor: BrandColors.champagneLight,
        side: BorderSide(color: BrandColors.champagne.withValues(alpha: 0.65)),
      ),
      icon: const Icon(Icons.group_add_outlined),
      label: Text(family == null ? 'Создать семью' : 'Новая семья'),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (openButton != null && constraints.maxWidth >= 500) {
          return Row(
            children: [
              Expanded(flex: 3, child: openButton),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: createButton),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (openButton != null) ...[openButton, const SizedBox(height: 10)],
            createButton,
          ],
        );
      },
    );
  }
}

class _WelcomeTag extends StatelessWidget {
  const _WelcomeTag({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: BrandColors.champagne.withValues(alpha: 0.22),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: BrandColors.champagne),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              color: BrandColors.mutedOnDark,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandIconPanel extends StatelessWidget {
  const _BrandIconPanel();

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(56),
          border: Border.all(
            color: BrandColors.champagne.withValues(alpha: 0.22),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 70,
              offset: Offset(0, 28),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(55),
          child: Image.asset(
            'assets/branding/family_meal_icon.png',
            fit: BoxFit.cover,
            filterQuality: FilterQuality.high,
          ),
        ),
      ),
    );
  }
}

class _BrandGlow extends StatelessWidget {
  const _BrandGlow({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              BrandColors.champagne.withValues(alpha: opacity),
              Colors.transparent,
            ],
          ),
        ),
      ),
    );
  }
}

class _BrandedLanguageButton extends StatelessWidget {
  const _BrandedLanguageButton();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: BrandColors.emeraldDeep.withValues(alpha: 0.72),
        shape: BoxShape.circle,
        border: Border.all(
          color: BrandColors.champagne.withValues(alpha: 0.32),
        ),
      ),
      child: const IconTheme(
        data: IconThemeData(color: BrandColors.champagneLight),
        child: LanguageMenuButton(compact: true),
      ),
    );
  }
}
