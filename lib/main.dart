import 'package:family_meal_ai/localization/app_material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'database/app_database.dart';
import 'localization/app_locale_controller.dart';
import 'localization/language_menu_button.dart';
import 'screens/create_family_screen.dart';
import 'screens/data_management_screen.dart';
import 'screens/family_summary_screen.dart';
import 'services/app_backup_service.dart';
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

  List<Family> _families = const [];
  int? _lastFamilyId;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadFamilies();
  }

  Future<void> _loadFamilies() async {
    try {
      final families = await _database.getAllFamilies();
      final preferences = await SharedPreferences.getInstance();
      final lastFamilyId = preferences.getInt(
        AppBackupService.lastFamilyPreferenceKey,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _families = families;
        _lastFamilyId = families.any((family) => family.id == lastFamilyId)
            ? lastFamilyId
            : null;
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

  Future<void> _createFamily() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const CreateFamilyScreen()),
    );
    if (mounted) await _loadFamilies();
  }

  Future<void> _openFamily(Family family) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(
      AppBackupService.lastFamilyPreferenceKey,
      family.id,
    );
    if (!mounted) return;
    setState(() => _lastFamilyId = family.id);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            FamilySummaryScreen(familyId: family.id, familyName: family.name),
      ),
    );
    if (mounted) await _loadFamilies();
  }

  Future<void> _openDataManagement() async {
    final restored = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const DataManagementScreen()),
    );
    if (restored == true && mounted) await _loadFamilies();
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
                        families: _families,
                        lastFamilyId: _lastFamilyId,
                        onOpen: _openFamily,
                        onCreate: _createFamily,
                        onDataManagement: _openDataManagement,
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
    required this.families,
    required this.lastFamilyId,
    required this.onOpen,
    required this.onCreate,
    required this.onDataManagement,
  });

  final bool isLoading;
  final List<Family> families;
  final int? lastFamilyId;
  final ValueChanged<Family> onOpen;
  final VoidCallback onCreate;
  final VoidCallback onDataManagement;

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
            families: families,
            lastFamilyId: lastFamilyId,
            onOpen: onOpen,
            onCreate: onCreate,
            onDataManagement: onDataManagement,
          ),
      ],
    );
  }
}

class _WelcomeActions extends StatelessWidget {
  const _WelcomeActions({
    required this.families,
    required this.lastFamilyId,
    required this.onOpen,
    required this.onCreate,
    required this.onDataManagement,
  });

  final List<Family> families;
  final int? lastFamilyId;
  final ValueChanged<Family> onOpen;
  final VoidCallback onCreate;
  final VoidCallback onDataManagement;

  @override
  Widget build(BuildContext context) {
    final orderedFamilies = [...families]
      ..sort((left, right) {
        if (left.id == lastFamilyId) return -1;
        if (right.id == lastFamilyId) return 1;
        return left.id.compareTo(right.id);
      });
    final createButton = OutlinedButton.icon(
      onPressed: onCreate,
      style: OutlinedButton.styleFrom(
        foregroundColor: BrandColors.champagneLight,
        side: BorderSide(color: BrandColors.champagne.withValues(alpha: 0.65)),
      ),
      icon: const Icon(Icons.group_add_outlined),
      label: Text(families.isEmpty ? 'Создать семью' : 'Новая семья'),
    );
    final backupButton = OutlinedButton.icon(
      onPressed: onDataManagement,
      style: OutlinedButton.styleFrom(
        foregroundColor: BrandColors.champagneLight,
        side: BorderSide(color: BrandColors.champagne.withValues(alpha: 0.42)),
      ),
      icon: const Icon(Icons.shield_outlined),
      label: const Text('Резервная копия'),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (orderedFamilies.isNotEmpty) ...[
          const Text(
            'ВАШИ СЕМЬИ',
            style: TextStyle(
              color: BrandColors.champagne,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: .8,
            ),
          ),
          const SizedBox(height: 10),
          for (final family in orderedFamilies) ...[
            _FamilyChoiceCard(
              family: family,
              isLastOpened: family.id == lastFamilyId,
              onTap: () => onOpen(family),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 4),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 500) {
              return Row(
                children: [
                  Expanded(child: createButton),
                  const SizedBox(width: 10),
                  Expanded(child: backupButton),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                createButton,
                const SizedBox(height: 10),
                backupButton,
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FamilyChoiceCard extends StatelessWidget {
  const _FamilyChoiceCard({
    required this.family,
    required this.isLastOpened,
    required this.onTap,
  });

  final Family family;
  final bool isLastOpened;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isLastOpened
                ? BrandColors.champagne.withValues(alpha: .13)
                : Colors.white.withValues(alpha: .055),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: BrandColors.champagne.withValues(
                alpha: isLastOpened ? .62 : .28,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: BrandColors.champagne.withValues(alpha: .14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.home_rounded,
                  color: BrandColors.champagne,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      family.name,
                      style: const TextStyle(
                        color: BrandColors.champagneLight,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (isLastOpened) ...[
                      const SizedBox(height: 2),
                      const Text(
                        'Последняя открытая',
                        style: TextStyle(
                          color: BrandColors.mutedOnDark,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_rounded,
                color: BrandColors.champagne,
              ),
            ],
          ),
        ),
      ),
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
