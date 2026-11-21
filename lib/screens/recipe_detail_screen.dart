import 'package:family_meal_ai/localization/app_material.dart';

import '../database/app_database.dart';
import '../services/recipe_image.dart';
import '../services/recipe_nutrition_calculator.dart';
import '../theme/app_theme.dart';

class RecipeDetailScreen extends StatefulWidget {
  final Recipe recipe;

  const RecipeDetailScreen({super.key, required this.recipe});

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  final AppDatabase _database = AppDatabase();
  final ScrollController _scrollController = ScrollController();

  List<RecipeIngredient> _ingredients = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadIngredients();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Widget _brandScrollbar(Widget child) {
    final persistent = AppBreakpoints.showsPersistentScrollbar(context);
    return ScrollbarTheme(
      data: ScrollbarTheme.of(context).copyWith(
        thumbColor: const WidgetStatePropertyAll(BrandColors.champagne),
        trackColor: WidgetStatePropertyAll(
          BrandColors.emeraldLight.withValues(alpha: .72),
        ),
        trackBorderColor: WidgetStatePropertyAll(
          BrandColors.champagne.withValues(alpha: .38),
        ),
        thickness: WidgetStatePropertyAll(persistent ? 10 : 5),
        radius: const Radius.circular(12),
      ),
      child: Scrollbar(
        controller: _scrollController,
        thumbVisibility: persistent,
        trackVisibility: persistent,
        interactive: persistent,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: child,
        ),
      ),
    );
  }

  Future<void> _loadIngredients() async {
    final ingredients = await _database.getRecipeIngredients(widget.recipe.id);

    if (!mounted) {
      return;
    }

    setState(() {
      _ingredients = ingredients;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final recipe = widget.recipe;
    final image = RecipeImage.assetForName(recipe.name);
    final compact = AppBreakpoints.isPhone(context);

    final calculatedNutrition = RecipeNutritionCalculator.calculatePerServing(
      _ingredients,
      recipe.servings,
    );

    final hasCalculatedNutrition = _ingredients.any(
      (ingredient) =>
          ingredient.weightGrams != null && ingredient.caloriesPer100g != null,
    );
    return Scaffold(
      backgroundColor: BrandColors.emeraldDeep,
      appBar: AppBar(
        backgroundColor: BrandColors.emeraldDeep,
        foregroundColor: BrandColors.champagneLight,
        titleTextStyle: const TextStyle(
          color: BrandColors.champagneLight,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        title: Text(recipe.name),
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [BrandColors.emerald, BrandColors.emeraldDeep],
          ),
        ),
        child: SafeArea(
          child: Theme(
            data: Theme.of(context).copyWith(
              textTheme: Theme.of(context).textTheme.apply(
                bodyColor: BrandColors.mutedOnDark,
                displayColor: BrandColors.champagneLight,
              ),
              iconTheme: const IconThemeData(color: BrandColors.champagne),
              colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: BrandColors.champagne,
                onSurface: BrandColors.champagneLight,
              ),
            ),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: BrandColors.mutedOnDark),
              child: _brandScrollbar(
                ResponsivePage(
                  maxWidth: 900,
                  padding: compact
                      ? const EdgeInsets.fromLTRB(12, 10, 12, 28)
                      : const EdgeInsets.fromLTRB(20, 18, 34, 40),
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    child: Container(
                      padding: EdgeInsets.all(compact ? 16 : 22),
                      decoration: BoxDecoration(
                        color: BrandColors.emeraldLight.withValues(alpha: .62),
                        borderRadius: BorderRadius.circular(compact ? 22 : 28),
                        border: Border.all(
                          color: BrandColors.champagne.withValues(alpha: .34),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: image == null
                                  ? const ColoredBox(
                                      color: BrandColors.emeraldLight,
                                      child: Icon(
                                        Icons.restaurant_rounded,
                                        size: 72,
                                        color: BrandColors.champagne,
                                      ),
                                    )
                                  : Image.asset(image, fit: BoxFit.cover),
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            recipe.name,
                            style: TextStyle(
                              color: BrandColors.champagneLight,
                              fontSize: compact ? 24 : 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 12),

                          if (recipe.description.isNotEmpty)
                            Text(
                              recipe.description,
                              style: const TextStyle(
                                color: BrandColors.mutedOnDark,
                                fontSize: 16,
                              ),
                            ),

                          const SizedBox(height: 24),

                          const Text(
                            'Пищевая ценность одной порции',
                            style: TextStyle(
                              color: BrandColors.champagneLight,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '${(hasCalculatedNutrition ? calculatedNutrition.calories : recipe.caloriesPerServing).round()} ккал',
                          ),
                          Text(
                            'Белки: ${(hasCalculatedNutrition ? calculatedNutrition.protein : recipe.proteinPerServing).round()} г',
                          ),
                          Text(
                            'Жиры: ${(hasCalculatedNutrition ? calculatedNutrition.fat : recipe.fatPerServing).round()} г',
                          ),
                          Text(
                            'Углеводы: ${(hasCalculatedNutrition ? calculatedNutrition.carbs : recipe.carbsPerServing).round()} г',
                          ),
                          const SizedBox(height: 8),

                          Text(
                            'Базовый рецепт: ${recipe.servings} порции',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),

                          if (recipe.prepMinutes != null) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(Icons.schedule, size: 20),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Время приготовления: ${recipe.prepMinutes} мин',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],

                          const SizedBox(height: 28),

                          const Text(
                            'Ингредиенты',
                            style: TextStyle(
                              color: BrandColors.champagneLight,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 12),

                          if (_isLoading)
                            const Center(
                              child: CircularProgressIndicator(
                                color: BrandColors.champagne,
                              ),
                            )
                          else if (_ingredients.isEmpty)
                            const Text('Ингредиенты не указаны')
                          else
                            ..._ingredients.map(
                              (ingredient) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    const Icon(Icons.circle, size: 7),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        ingredient.name,
                                        style: const TextStyle(fontSize: 16),
                                      ),
                                    ),
                                    Text(
                                      '${_formatAmount(ingredient.amount)} '
                                      '${ingredient.unit}',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                          const SizedBox(height: 28),

                          const Text(
                            'Приготовление',
                            style: TextStyle(
                              color: BrandColors.champagneLight,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 12),

                          if (recipe.instructions.trim().isEmpty)
                            const Text('Инструкция приготовления не указана')
                          else
                            Text(
                              recipe.instructions.trim(),
                              style: const TextStyle(fontSize: 16, height: 1.5),
                            ),

                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatAmount(double amount) {
    if (amount == amount.roundToDouble()) {
      return amount.round().toString();
    }

    return amount.toStringAsFixed(1);
  }
}
