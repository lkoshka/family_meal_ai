import 'package:family_meal_ai/localization/app_material.dart';

import '../database/app_database.dart';
import '../localization/language_menu_button.dart';
import '../services/nutrition_calculator.dart';
import '../services/family_menu_planner.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_logo.dart';
import 'recipes_screen.dart';
import 'weekly_plan_screen.dart';
import 'family_members_screen.dart';
import 'member_profile_screen.dart';
import 'member_weight_progress_screen.dart';
import 'pantry_screen.dart';

class FamilySummaryScreen extends StatefulWidget {
  final int familyId;
  final String familyName;

  const FamilySummaryScreen({
    super.key,
    required this.familyId,
    required this.familyName,
  });

  @override
  State<FamilySummaryScreen> createState() => _FamilySummaryScreenState();
}

class _FamilySummaryScreenState extends State<FamilySummaryScreen> {
  final AppDatabase _database = AppDatabase();
  final ScrollController _scrollController = ScrollController();

  List<FamilyMember> _members = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    final members = await _database.getFamilyMembers(widget.familyId);

    if (!mounted) {
      return;
    }

    setState(() {
      _members = members;
      _isLoading = false;
    });
  }

  String _goalText(String? goal) {
    switch (goal) {
      case 'weight_loss':
        return 'Снижение веса';
      case 'maintenance':
        return 'Поддержание веса';
      case 'weight_gain':
        return 'Набор веса';
      case 'muscle':
        return 'Мышцы и физическая форма';
      case 'healthy':
        return 'Здоровое питание';
      default:
        return 'Не указана';
    }
  }

  String _activityText(String? activity) {
    switch (activity) {
      case 'sedentary':
        return 'Минимальная';
      case 'light':
        return 'Лёгкая';
      case 'moderate':
        return 'Средняя';
      case 'high':
        return 'Высокая';
      case 'very_high':
        return 'Очень высокая';
      default:
        return 'Не указана';
    }
  }

  String _dietText(String? dietType) {
    switch (dietType) {
      case 'omnivore':
        return 'Обычное питание';
      case 'keto':
        return 'Кето';
      case 'paleo':
        return 'Палео';
      case 'high_protein':
        return 'Высокобелковое';
      case 'mediterranean':
        return 'Средиземноморское';
      case 'vegetarian':
        return 'Вегетарианское';
      case 'vegan':
        return 'Веганское';
      case 'pescatarian':
        return 'Пескетарианское';
      case 'kosher':
        return 'Кошерное';
      case 'halal':
        return 'Халяль';
      default:
        return 'Не указано';
    }
  }

  int? _age(DateTime? birthDate) {
    if (birthDate == null) {
      return null;
    }

    final today = DateTime.now();

    var age = today.year - birthDate.year;

    if (today.month < birthDate.month ||
        (today.month == birthDate.month && today.day < birthDate.day)) {
      age--;
    }

    return age;
  }

  Future<void> _editMember(FamilyMember member) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            MemberProfileScreen(memberId: member.id, memberName: member.name),
      ),
    );
    if (mounted) await _loadMembers();
  }

  Future<void> _openWeightProgress(FamilyMember member) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MemberWeightProgressScreen(
          memberId: member.id,
          memberName: member.name,
        ),
      ),
    );
    if (mounted) await _loadMembers();
  }

  Widget _buildDinnerTargets(FamilyMember member) {
    final plan = FamilyMenuPlanner.createMealPlan(members: _members);

    FamilyMealPortion? portion;
    for (final item in plan.portions) {
      if (item.memberId == member.id) {
        portion = item;
        break;
      }
    }

    if (portion == null) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.055),
        border: Border.all(
          color: BrandColors.champagne.withValues(alpha: 0.28),
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.dinner_dining,
                size: 20,
                color: BrandColors.emeraldLight,
              ),
              SizedBox(width: 8),
              Text(
                'Цель на семейный ужин',
                style: TextStyle(
                  color: BrandColors.champagneLight,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 18,
            runSpacing: 10,
            children: [
              _targetItem('Калории', '${portion.calories.round()} ккал'),
              _targetItem('Белки', '${portion.proteinGrams.round()} г'),
              _targetItem('Жиры', '${portion.fatGrams.round()} г'),
              _targetItem('Углеводы', '${portion.carbsGrams.round()} г'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNutritionTargets(FamilyMember member) {
    if (member.birthDate == null ||
        member.gender == null ||
        member.heightCm == null ||
        member.weightKg == null) {
      return Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: BrandColors.champagne.withValues(alpha: 0.09),
          border: Border.all(
            color: BrandColors.champagne.withValues(alpha: 0.2),
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Row(
          children: [
            Icon(Icons.info_outline, color: BrandColors.champagneLight),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Заполните анкету, чтобы рассчитать питание.',
                style: TextStyle(color: BrandColors.champagneLight),
              ),
            ),
          ],
        ),
      );
    }

    try {
      final targets = NutritionCalculator.calculate(member);

      return Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: BrandColors.champagne.withValues(alpha: 0.09),
          border: Border.all(
            color: BrandColors.champagne.withValues(alpha: 0.2),
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Расчёт питания',
              style: TextStyle(
                color: BrandColors.champagneLight,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 18,
              runSpacing: 10,
              children: [
                _targetItem('Калории', '${targets.calories.round()} ккал'),
                _targetItem('Белки', '${targets.proteinGrams.round()} г'),
                _targetItem('Жиры', '${targets.fatGrams.round()} г'),
                _targetItem('Углеводы', '${targets.carbsGrams.round()} г'),
              ],
            ),
          ],
        ),
      );
    } catch (e) {
      return Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text('Расчёт пока недоступен: $e'),
      );
    }
  }

  Widget _targetItem(String label, String value) {
    return SizedBox(
      width: 120,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: BrandColors.mutedOnDark,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: BrandColors.champagneLight,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            BrandColors.emeraldLight.withValues(alpha: 0.95),
            BrandColors.emeraldDeep.withValues(alpha: 0.98),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(color: BrandColors.champagneLight),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: BrandColors.mutedOnDark),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, size: 16, color: color),
            ],
          ),
        ),
      ),
    );
  }

  Widget _memberCard(FamilyMember member, int index) {
    final age = _age(member.birthDate);
    final accents = [
      BrandColors.emeraldLight,
      BrandColors.champagne,
      BrandColors.emerald,
    ];
    final accent = accents[index % accents.length];
    final avatarForeground = accent == BrandColors.champagne
        ? BrandColors.emerald
        : accent;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            BrandColors.emeraldLight.withValues(alpha: 0.82),
            BrandColors.emeraldDeep.withValues(alpha: 0.96),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: BrandColors.champagne.withValues(alpha: 0.22),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 26,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(17),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    member.name.trim().isEmpty
                        ? '?'
                        : member.name.trim()[0].toUpperCase(),
                    style: TextStyle(
                      color: avatarForeground,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        member.name,
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(color: BrandColors.champagneLight),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (age != null) '$age лет',
                          _dietText(member.dietType),
                        ].join(' · '),
                        style: const TextStyle(color: BrandColors.mutedOnDark),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: BrandColors.champagne.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: BrandColors.champagne.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Text(
                    'Профиль готов',
                    style: TextStyle(
                      color: BrandColors.champagneLight,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _InfoPill(
                  icon: Icons.flag_outlined,
                  text: _goalText(member.goal),
                ),
                _InfoPill(
                  icon: Icons.directions_run_rounded,
                  text: _activityText(member.activity),
                ),
                if (member.heightCm != null)
                  _InfoPill(
                    icon: Icons.height_rounded,
                    text: '${member.heightCm!.round()} см',
                  ),
                if (member.weightKg != null)
                  _InfoPill(
                    icon: Icons.monitor_weight_outlined,
                    text: '${member.weightKg!.toStringAsFixed(1)} кг',
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _editMember(member),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: BrandColors.champagneLight,
                    backgroundColor: Colors.white.withValues(alpha: 0.04),
                    side: BorderSide(
                      color: BrandColors.champagne.withValues(alpha: 0.55),
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Редактировать профиль'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _openWeightProgress(member),
                  style: FilledButton.styleFrom(
                    backgroundColor: BrandColors.champagne,
                    foregroundColor: BrandColors.emeraldDeep,
                  ),
                  icon: const Icon(Icons.monitor_weight_outlined),
                  label: const Text('Прогресс веса'),
                ),
              ],
            ),
            _buildNutritionTargets(member),
            _buildDinnerTargets(member),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        backgroundColor: BrandColors.emeraldDeep,
        foregroundColor: BrandColors.champagneLight,
        title: const SizedBox(height: 36, child: BrandLogo(maxWidth: 190)),
        actions: [
          const LanguageMenuButton(compact: true),
          IconButton(
            tooltip: context.tr('Продукты дома'),
            icon: const Icon(Icons.kitchen_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PantryScreen(familyId: widget.familyId),
              ),
            ),
          ),
          IconButton(
            tooltip: context.tr('Профили семьи'),
            icon: const Icon(Icons.groups_2_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => FamilyMembersScreen(
                  familyId: widget.familyId,
                  familyName: widget.familyName,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      backgroundColor: BrandColors.emeraldDeep,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [BrandColors.emerald, BrandColors.emeraldDeep],
          ),
        ),
        child: SafeArea(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(
                    color: BrandColors.champagne,
                  ),
                )
              : ScrollbarTheme(
                  data: const ScrollbarThemeData(
                    thumbColor: WidgetStatePropertyAll<Color>(
                      BrandColors.champagne,
                    ),
                    trackColor: WidgetStatePropertyAll<Color>(
                      Color(0x26000000),
                    ),
                    trackBorderColor: WidgetStatePropertyAll<Color>(
                      Color(0x44F0C37A),
                    ),
                  ),
                  child: Scrollbar(
                    controller: _scrollController,
                    thumbVisibility: true,
                    trackVisibility: true,
                    interactive: true,
                    thickness: 8,
                    radius: const Radius.circular(12),
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context)
                          .copyWith(scrollbars: false),
                      child: ResponsivePage(
                        maxWidth: 1140,
                        padding: const EdgeInsets.fromLTRB(20, 18, 28, 40),
                        child: ListView(
                          controller: _scrollController,
                          children: [
                            Container(
                              clipBehavior: Clip.antiAlias,
                              constraints: const BoxConstraints(minHeight: 230),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    BrandColors.emeraldLight,
                                    BrandColors.emeraldDeep,
                                  ],
                                ),
                                image: const DecorationImage(
                                  image: AssetImage(
                                    'assets/branding/family_meal_icon.png',
                                  ),
                                  fit: BoxFit.contain,
                                  alignment: Alignment.centerRight,
                                  opacity: 0.28,
                                ),
                                borderRadius: BorderRadius.circular(30),
                                border: Border.fromBorderSide(
                                  BorderSide(color: Color(0x55F0C37A)),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x50000000),
                                    blurRadius: 34,
                                    offset: Offset(0, 18),
                                  ),
                                ],
                              ),
                              child: Container(
                                padding: const EdgeInsets.all(26),
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Color(0xF2012A1F),
                                      Color(0xC8012A1F),
                                      Color(0x08012A1F),
                                    ],
                                    stops: [0, .58, 1],
                                  ),
                                ),
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 470,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'ВАША НЕДЕЛЯ',
                                          style: TextStyle(
                                            color: BrandColors.champagne,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 1,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          'Добро пожаловать, ${widget.familyName}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineLarge
                                              ?.copyWith(
                                                color:
                                                    BrandColors.champagneLight,
                                              ),
                                        ),
                                        const SizedBox(height: 9),
                                        Text(
                                          '${_members.length} участника · личные порции · один общий список покупок',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyLarge
                                              ?.copyWith(
                                                color: BrandColors.mutedOnDark,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final stacked = constraints.maxWidth < 720;
                                final cardWidth = stacked
                                    ? constraints.maxWidth
                                    : (constraints.maxWidth - 24) / 3;

                                final cards = [
                                  _actionCard(
                                    icon: Icons.calendar_month_rounded,
                                    title: 'Меню на неделю',
                                    subtitle: 'Порции, замены и покупки',
                                    color: BrandColors.champagne,
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => WeeklyPlanScreen(
                                          familyId: widget.familyId,
                                        ),
                                      ),
                                    ),
                                  ),
                                  _actionCard(
                                    icon: Icons.auto_stories_outlined,
                                    title: 'Рецепты',
                                    subtitle: 'Подбор и адаптация для семьи',
                                    color: BrandColors.champagne,
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => RecipesScreen(
                                          familyId: widget.familyId,
                                        ),
                                      ),
                                    ),
                                  ),
                                  _actionCard(
                                    icon: Icons.shopping_bag_outlined,
                                    title: 'Покупки и запасы',
                                    subtitle:
                                        'Что есть дома и что нужно купить',
                                    color: BrandColors.champagne,
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => PantryScreen(
                                          familyId: widget.familyId,
                                        ),
                                      ),
                                    ),
                                  ),
                                ];

                                return Wrap(
                                  spacing: 12,
                                  runSpacing: 12,
                                  children: [
                                    for (final card in cards)
                                      SizedBox(width: cardWidth, child: card),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 28),
                            Text(
                              'Ваша семья',
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(color: BrandColors.champagneLight),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Цели и расчёты учитываются в общем меню автоматически.',
                              style: TextStyle(color: BrandColors.mutedOnDark),
                            ),
                            const SizedBox(height: 14),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final twoColumns = constraints.maxWidth >= 900;
                                final cardWidth = twoColumns
                                    ? (constraints.maxWidth - 14) / 2
                                    : constraints.maxWidth;

                                return Wrap(
                                  spacing: 14,
                                  runSpacing: 14,
                                  children: [
                                    for (
                                      var index = 0;
                                      index < _members.length;
                                      index++
                                    )
                                      SizedBox(
                                        width: cardWidth,
                                        child: _memberCard(
                                          _members[index],
                                          index,
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: BrandColors.champagne.withValues(alpha: 0.42),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: BrandColors.champagne),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: const TextStyle(
                color: BrandColors.mutedOnDark,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
