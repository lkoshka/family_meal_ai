import 'package:family_meal_ai/localization/app_material.dart';

import '../database/app_database.dart';
import '../services/family_meal_compatibility_service.dart';
import '../services/recipe_image.dart';
import 'recipe_detail_screen.dart';
import 'weekly_plan_screen.dart';

class RecipesScreen extends StatefulWidget {
  const RecipesScreen({super.key, required this.familyId});
  final int familyId;

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  final AppDatabase _database = AppDatabase();
  final TextEditingController _searchController = TextEditingController();
  List<Recipe> _recipes = [];
  List<FamilyMember> _members = [];
  bool _isLoading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadRecipes();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRecipes() async {
    final recipes = await _database.getAllRecipes();
    final members = await _database.getFamilyMembers(widget.familyId);
    if (!mounted) return;
    setState(() {
      _recipes = recipes;
      _members = members;
      _isLoading = false;
    });
  }

  List<Recipe> get _filteredRecipes {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _recipes;
    final locale = Localizations.localeOf(context);
    return _recipes
        .where(
          (recipe) =>
              recipe.name.toLowerCase().contains(query) ||
              recipe.description.toLowerCase().contains(query) ||
              AppTranslations.instance
                  .translate(recipe.name, locale)
                  .toLowerCase()
                  .contains(query) ||
              AppTranslations.instance
                  .translate(recipe.description, locale)
                  .toLowerCase()
                  .contains(query),
        )
        .toList();
  }

  Future<FamilyMealCompatibilityResult> _checkCompatibility(
    Recipe recipe,
  ) async {
    final ingredients = await _database.getRecipeIngredients(recipe.id);
    return FamilyMealCompatibilityService.checkRecipe(
      recipe: recipe,
      members: _members,
      ingredients: ingredients,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Рецепты'),
        actions: [
          IconButton(
            tooltip: context.tr('План питания на неделю'),
            icon: const Icon(Icons.calendar_month_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => WeeklyPlanScreen(familyId: widget.familyId),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      decoration: InputDecoration(
                        hintText: context.tr('Найти рецепт или продукт'),
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: context.tr('Очистить'),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: _filteredRecipes.isEmpty
                        ? const Center(child: Text('Ничего не найдено'))
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final columns = constraints.maxWidth >= 1100
                                  ? 4
                                  : constraints.maxWidth >= 760
                                  ? 3
                                  : constraints.maxWidth >= 520
                                  ? 2
                                  : 1;
                              return GridView.builder(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  4,
                                  16,
                                  24,
                                ),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      crossAxisSpacing: 14,
                                      mainAxisSpacing: 14,
                                      childAspectRatio: columns == 1
                                          ? 1.65
                                          : .78,
                                    ),
                                itemCount: _filteredRecipes.length,
                                itemBuilder: (context, index) =>
                                    _recipeCard(_filteredRecipes[index]),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _recipeCard(Recipe recipe) {
    final image = RecipeImage.assetForName(recipe.name);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => RecipeDetailScreen(recipe: recipe)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 6,
              child: SizedBox(
                width: double.infinity,
                child: image == null
                    ? const ColoredBox(
                        color: Color(0xFFF5E9DF),
                        child: Icon(Icons.restaurant_rounded, size: 52),
                      )
                    : Image.asset(image, fit: BoxFit.cover),
              ),
            ),
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recipe.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        _metric(
                          Icons.local_fire_department_outlined,
                          '${recipe.caloriesPerServing.round()} ккал',
                        ),
                        _metric(
                          Icons.schedule_rounded,
                          '${recipe.prepMinutes ?? '?'} мин',
                        ),
                      ],
                    ),
                    const Spacer(),
                    FutureBuilder<FamilyMealCompatibilityResult>(
                      future: _checkCompatibility(recipe),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return const SizedBox(height: 20);
                        }
                        final compatible =
                            snapshot.data!.level ==
                            MealCompatibilityLevel.compatible;
                        return Row(
                          children: [
                            Icon(
                              compatible
                                  ? Icons.favorite_rounded
                                  : Icons.tune_rounded,
                              size: 17,
                              color: compatible
                                  ? const Color(0xFF4F8A68)
                                  : Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                compatible
                                    ? 'Подходит всей семье'
                                    : 'Можно адаптировать',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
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
          ],
        ),
      ),
    );
  }

  Widget _metric(IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 17),
      const SizedBox(width: 4),
      Text(text, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
