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
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(18),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 820;
                      final copy = _WelcomeCopy(
                        isLoading: _isLoading,
                        family: _existingFamily,
                        onContinue: _openExistingFamily,
                        onCreate: _createFamily,
                      );
                      final image = ClipRRect(
                        borderRadius: BorderRadius.circular(34),
                        child: AspectRatio(
                          aspectRatio: wide ? 0.95 : 1.55,
                          child: Image.asset(
                            'assets/images/family_meal_hero.png',
                            fit: BoxFit.cover,
                            alignment: Alignment.centerRight,
                          ),
                        ),
                      );
                      return Container(
                        padding: EdgeInsets.all(wide ? 26 : 14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(40),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x14000000),
                              blurRadius: 50,
                              offset: Offset(0, 20),
                            ),
                          ],
                        ),
                        child: wide
                            ? Row(
                                children: [
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.all(28),
                                      child: copy,
                                    ),
                                  ),
                                  const SizedBox(width: 24),
                                  Expanded(child: image),
                                ],
                              )
                            : Column(
                                children: [
                                  image,
                                  const SizedBox(height: 22),
                                  copy,
                                ],
                              ),
                      );
                    },
                  ),
                ),
              ),
            ),
            const PositionedDirectional(
              top: 10,
              end: 10,
              child: LanguageMenuButton(),
            ),
          ],
        ),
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
            color: AppColors.sageSoft,
            borderRadius: BorderRadius.circular(99),
          ),
          child: const Text(
            'УМНОЕ ПИТАНИЕ ДЛЯ СЕМЬИ',
            style: TextStyle(
              color: Color(0xFF355B3B),
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Family Meal AI',
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        const SizedBox(height: 14),
        Text(
          'Меню, которое подходит каждому.',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(color: AppColors.coralDark),
        ),
        const SizedBox(height: 14),
        Text(
          'Планируйте неделю, учитывайте цели и ограничения семьи, '
          'а список покупок соберётся автоматически.',
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: AppColors.muted),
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
          const Center(child: CircularProgressIndicator())
        else ...[
          if (family != null)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onContinue,
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text('Открыть меню семьи «${family!.name}»'),
              ),
            ),
          if (family != null) const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.group_add_outlined),
              label: Text(family == null ? 'Создать семью' : 'Новая семья'),
            ),
          ),
        ],
      ],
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
        color: Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: AppColors.sage),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
