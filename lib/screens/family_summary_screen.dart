import 'package:family_meal_ai/localization/app_material.dart';

import '../database/app_database.dart';
import '../localization/language_menu_button.dart';
import '../services/nutrition_calculator.dart';
import '../services/family_menu_planner.dart';
import '../theme/app_theme.dart';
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

  List<FamilyMember> _members = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadMembers();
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

    final portion = plan.portions.firstWhere(
      (item) => item.memberId == member.id,
    );

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.dinner_dining, size: 20),
              SizedBox(width: 8),
              Text(
                'Цель на семейный ужин',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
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
    try {
      final targets = NutritionCalculator.calculate(member);

      return Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Расчёт питания',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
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
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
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
    return Card(
      clipBehavior: Clip.antiAlias,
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
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _memberCard(FamilyMember member, int index) {
    final age = _age(member.birthDate);
    final accents = [AppColors.coral, AppColors.sage, AppColors.honey];
    final accent = accents[index % accents.length];
    return Card(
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
                      color: accent,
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
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (age != null) '$age лет',
                          _dietText(member.dietType),
                        ].join(' · '),
                        style: const TextStyle(color: AppColors.muted),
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
                    color: AppColors.sageSoft,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text(
                    'Профиль готов',
                    style: TextStyle(
                      color: Color(0xFF355B3B),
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
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Редактировать профиль'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _openWeightProgress(member),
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
        title: const Text('Главная'),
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
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : ResponsivePage(
                child: ListView(
                  children: [
                    Container(
                      clipBehavior: Clip.antiAlias,
                      constraints: const BoxConstraints(minHeight: 230),
                      decoration: BoxDecoration(
                        image: const DecorationImage(
                          image: AssetImage(
                            'assets/images/family_meal_hero.png',
                          ),
                          fit: BoxFit.cover,
                          alignment: Alignment.centerRight,
                        ),
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(26),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Color(0xF7FFF9F1),
                              Color(0xCFFFF9F1),
                              Color(0x00FFF9F1),
                            ],
                            stops: [0, .48, .82],
                          ),
                        ),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 470),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'ВАША НЕДЕЛЯ',
                                  style: TextStyle(
                                    color: AppColors.coralDark,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Добро пожаловать, ${widget.familyName}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineLarge,
                                ),
                                const SizedBox(height: 9),
                                Text(
                                  '${_members.length} участника · личные порции · один общий список покупок',
                                  style: Theme.of(context).textTheme.bodyLarge
                                      ?.copyWith(color: AppColors.muted),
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
                        final stacked = constraints.maxWidth < 680;
                        final recipes = _actionCard(
                          icon: Icons.auto_stories_outlined,
                          title: 'Рецепты',
                          subtitle: 'Подбор и адаптация для семьи',
                          color: AppColors.sage,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  RecipesScreen(familyId: widget.familyId),
                            ),
                          ),
                        );
                        final menu = _actionCard(
                          icon: Icons.calendar_month_rounded,
                          title: 'Меню на неделю',
                          subtitle: 'Порции, замены и покупки',
                          color: AppColors.coral,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  WeeklyPlanScreen(familyId: widget.familyId),
                            ),
                          ),
                        );
                        return stacked
                            ? Column(
                                children: [
                                  menu,
                                  const SizedBox(height: 10),
                                  recipes,
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(child: menu),
                                  const SizedBox(width: 12),
                                  Expanded(child: recipes),
                                ],
                              );
                      },
                    ),
                    const SizedBox(height: 28),
                    Text(
                      'Ваша семья',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Цели и расчёты учитываются в общем меню автоматически.',
                      style: TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 14),
                    for (var index = 0; index < _members.length; index++) ...[
                      _memberCard(_members[index], index),
                      const SizedBox(height: 12),
                    ],
                  ],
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
        color: AppColors.background,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.sage),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}
