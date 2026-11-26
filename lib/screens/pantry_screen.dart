import 'package:family_meal_ai/localization/app_material.dart';

import '../database/app_database.dart';
import '../services/food_product_seeder.dart';
import '../services/pantry_nutrition.dart';
import '../theme/app_theme.dart';
import '../widgets/catalog_product_picker.dart';

class PantryScreen extends StatefulWidget {
  final int familyId;

  const PantryScreen({super.key, required this.familyId});

  @override
  State<PantryScreen> createState() => _PantryScreenState();
}

class _PantryScreenState extends State<PantryScreen> {
  final AppDatabase _database = AppDatabase();
  final ScrollController _scrollController = ScrollController();
  Future<void>? _catalogFuture;

  List<PantryProduct> _products = [];
  Map<int, FoodProduct> _catalogProducts = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadProducts();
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

  Future<void> _loadProducts() async {
    try {
      final products = await _database.getAllProducts(widget.familyId);
      final catalogProducts = <int, FoodProduct>{};
      for (final product in products) {
        final match = await _database.getFoodProductByExactName(product.name);
        if (match != null) catalogProducts[product.id] = match;
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _products = products;
        _catalogProducts = catalogProducts;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isLoading = false;
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Ошибка загрузки продуктов: $e')));
    }
  }

  Future<void> _addProduct() async {
    final nameController = TextEditingController();
    final amountController = TextEditingController();
    final catalogReady = _catalogFuture ??= _loadCatalog();
    FoodProduct? selectedCatalogProduct;

    String unit = 'шт.';

    final dialogRoute = DialogRoute<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              title: const Text('Добавить продукт'),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CatalogProductPicker(
                        database: _database,
                        catalogReady: catalogReady,
                        controller: nameController,
                        onProductSelected: (product) {
                          selectedCatalogProduct = product;
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: amountController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: InputDecoration(
                                labelText: dialogContext.tr('Количество'),
                                hintText: '10',
                                border: const OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: unit,
                              decoration: InputDecoration(
                                labelText: dialogContext.tr('Единица'),
                                border: const OutlineInputBorder(),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'шт.',
                                  child: Text('шт.'),
                                ),
                                DropdownMenuItem(value: 'г', child: Text('г')),
                                DropdownMenuItem(
                                  value: 'кг',
                                  child: Text('кг'),
                                ),
                                DropdownMenuItem(
                                  value: 'мл',
                                  child: Text('мл'),
                                ),
                                DropdownMenuItem(value: 'л', child: Text('л')),
                                DropdownMenuItem(
                                  value: 'уп.',
                                  child: Text('уп.'),
                                ),
                                DropdownMenuItem(
                                  value: 'банка',
                                  child: Text('банка'),
                                ),
                                DropdownMenuItem(
                                  value: 'пачка',
                                  child: Text('пачка'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setDialogState(() {
                                    unit = value;
                                  });
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () async {
                    final name =
                        selectedCatalogProduct?.name ??
                        nameController.text.trim();
                    final amount = amountController.text.trim();

                    if (name.isEmpty || amount.isEmpty) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text('Введите продукт и количество'),
                        ),
                      );
                      return;
                    }

                    try {
                      await _database.addProduct(
                        familyId: widget.familyId,
                        name: name,
                        amount: amount,
                        unit: unit,
                        weightGrams: pantryWeightGrams(amount, unit),
                      );

                      if (!dialogContext.mounted) {
                        return;
                      }

                      Navigator.pop(dialogContext);
                    } catch (e) {
                      if (!dialogContext.mounted) {
                        return;
                      }

                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        SnackBar(
                          content: Text('Ошибка сохранения продукта: $e'),
                        ),
                      );
                    }
                  },
                  child: const Text('Сохранить'),
                ),
              ],
            );
          },
        );
      },
    );

    await Navigator.of(context).push(dialogRoute);
    await dialogRoute.completed;

    nameController.dispose();
    amountController.dispose();

    if (!mounted) {
      return;
    }

    await _loadProducts();
  }

  Future<void> _loadCatalog() async {
    try {
      await FoodProductSeeder.seedIfNeeded(
        _database,
        manifestAsset: 'assets/data/usda_catalog_manifest.json',
        productsAsset: 'assets/data/usda_food_products.json',
      );
    } catch (_) {
      // A later attempt can retry a failed import; a partial import is rolled back.
      _catalogFuture = null;
      rethrow;
    }
  }

  Future<void> _removeProduct(int id) async {
    try {
      await _database.deleteProduct(id);

      if (!mounted) {
        return;
      }

      await _loadProducts();
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Ошибка удаления продукта: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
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
        title: const Text('Покупки и запасы'),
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
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(
                    color: BrandColors.champagne,
                  ),
                )
              : _products.isEmpty
              ? _buildEmptyState()
              : _buildProductList(),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.inventory_2_outlined,
              size: 60,
              color: BrandColors.champagne,
            ),
            const SizedBox(height: 16),
            const Text(
              'Продуктов пока нет',
              style: TextStyle(
                color: BrandColors.champagneLight,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Добавьте продукты, которые сейчас есть дома. '
              'Они будут учитываться при планировании меню.',
              textAlign: TextAlign.center,
              style: TextStyle(color: BrandColors.mutedOnDark),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _addProduct,
              style: FilledButton.styleFrom(
                backgroundColor: BrandColors.champagne,
                foregroundColor: BrandColors.emeraldDeep,
              ),
              icon: const Icon(Icons.add),
              label: const Text('Добавить продукт'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductList() {
    return Column(
      children: [
        Expanded(
          child: _brandScrollbar(
            ListView.builder(
              controller: _scrollController,
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                AppBreakpoints.showsPersistentScrollbar(context) ? 30 : 16,
                16,
              ),
              itemCount: _products.length,
              itemBuilder: (context, index) {
                final product = _products[index];
                final catalogProduct = _catalogProducts[product.id];
                final displayName = catalogProduct == null
                    ? product.name
                    : AppTranslations.instance.localizedFoodName(
                        name: catalogProduct.name,
                        nameEn: catalogProduct.nameEn,
                        locale: Localizations.localeOf(context),
                      );

                return Card(
                  color: BrandColors.emeraldLight.withValues(alpha: .78),
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: BrandColors.champagne.withValues(alpha: .34),
                    ),
                  ),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: BrandColors.champagne,
                      foregroundColor: BrandColors.emeraldDeep,
                      child: Icon(Icons.shopping_basket_outlined),
                    ),
                    title: Text(
                      displayName,
                      style: const TextStyle(
                        color: BrandColors.champagneLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${product.amount} ${product.unit}',
                          style: const TextStyle(
                            color: BrandColors.mutedOnDark,
                          ),
                        ),
                        if (catalogProduct != null)
                          Text(
                            pantryNutritionLabel(
                              amount: product.amount,
                              unit: product.unit,
                              savedWeightGrams: product.weightGrams,
                              caloriesPer100g: catalogProduct.caloriesPer100g,
                              proteinPer100g: catalogProduct.proteinPer100g,
                              fatPer100g: catalogProduct.fatPer100g,
                              carbsPer100g: catalogProduct.carbsPer100g,
                            ),
                            style: const TextStyle(
                              color: BrandColors.mutedOnDark,
                            ),
                          ),
                      ],
                    ),
                    trailing: IconButton(
                      color: BrandColors.champagne,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () {
                        _removeProduct(product.id);
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _addProduct,
              style: FilledButton.styleFrom(
                backgroundColor: BrandColors.champagne,
                foregroundColor: BrandColors.emeraldDeep,
              ),
              icon: const Icon(Icons.add),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Добавить продукт', style: TextStyle(fontSize: 17)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
