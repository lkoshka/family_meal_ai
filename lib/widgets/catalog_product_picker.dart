import 'dart:async';

import 'package:family_meal_ai/localization/app_material.dart';

import '../database/app_database.dart';

/// Provides local suggestions while leaving the text field editable.
class CatalogProductPicker extends StatefulWidget {
  const CatalogProductPicker({
    super.key,
    required this.database,
    required this.catalogReady,
    required this.controller,
    this.onProductSelected,
  });

  final AppDatabase database;
  final Future<void> catalogReady;
  final TextEditingController controller;
  final ValueChanged<FoodProduct?>? onProductSelected;

  @override
  State<CatalogProductPicker> createState() => _CatalogProductPickerState();
}

class _CatalogProductPickerState extends State<CatalogProductPicker> {
  static final _hebrewLetter = RegExp(r'[\u05d0-\u05ea]');
  static const _suggestionLimit = 20;

  Timer? _debounce;
  int _searchToken = 0;
  bool _ready = false;
  bool _loading = false;
  String? _error;
  List<FoodProduct> _matches = const [];
  String? _selectedDisplayText;

  Locale _suggestionLocale(String query) => _hebrewLetter.hasMatch(query)
      ? const Locale('he')
      : Localizations.localeOf(context);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
    _waitForCatalog();
  }

  Future<void> _waitForCatalog() async {
    try {
      await widget.catalogReady;
      if (!mounted) {
        return;
      }
      setState(() => _ready = true);
      _onTextChanged();
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(
        () => _error = 'Каталог пока недоступен. Можно ввести продукт вручную.',
      );
    }
  }

  void _onTextChanged() {
    _debounce?.cancel();
    final token = ++_searchToken;
    final query = widget.controller.text.trim();
    if (_selectedDisplayText != null && query != _selectedDisplayText) {
      _selectedDisplayText = null;
      widget.onProductSelected?.call(null);
    }
    if (!_ready || query.length < 2) {
      if (mounted) {
        setState(() {
          _matches = const [];
          _loading = false;
        });
      }
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      try {
        final found = await _search(query, _suggestionLocale(query));
        if (!mounted || token != _searchToken) {
          return;
        }
        setState(() {
          _matches = found;
          _loading = false;
        });
      } catch (_) {
        if (!mounted || token != _searchToken) {
          return;
        }
        setState(() {
          _matches = const [];
          _loading = false;
          _error = 'Ошибка поиска. Можно ввести продукт вручную.';
        });
      }
    });
  }

  Future<List<FoodProduct>> _search(String query, Locale locale) async {
    final translations = AppTranslations.instance;
    final database = widget.database;
    final canonicalQuery = translations.canonicalFoodQuery(query, locale);
    if (locale.languageCode != 'he') {
      return database.searchFoodProducts(canonicalQuery);
    }

    final hebrewMatches = await database.getFoodProductsByExactNames(
      translations.matchingHebrewFoodNames(query),
    );
    final preferred = hebrewMatches.isNotEmpty
        ? hebrewMatches
        : await database.searchFoodProducts(
            canonicalQuery,
            restrictToNames: translations.hebrewFoodNames,
          );
    if (preferred.length >= _suggestionLimit) {
      return preferred.take(_suggestionLimit).toList();
    }

    final otherMatches = await database.searchFoodProducts(
      hebrewMatches.isEmpty ? canonicalQuery : query,
    );
    final seen = preferred.map((product) => product.id).toSet();
    return [
      ...preferred,
      ...otherMatches
          .where((product) => seen.add(product.id))
          .take(_suggestionLimit - preferred.length),
    ];
  }

  @override
  void dispose() {
    _searchToken++;
    _debounce?.cancel();
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: widget.controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: context.tr('Продукт'),
            hintText: context.tr('Например: яйца или яблоко'),
            border: const OutlineInputBorder(),
          ),
        ),
        if (!_ready && _error == null) ...[
          const SizedBox(height: 8),
          const Text('Загружаем каталог продуктов…'),
          const LinearProgressIndicator(),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        if (_loading) const LinearProgressIndicator(),
        if (_matches.isNotEmpty)
          SizedBox(
            height: 190,
            child: ListView.builder(
              itemCount: _matches.length,
              itemBuilder: (context, index) {
                final product = _matches[index];
                final displayName = AppTranslations.instance.localizedFoodName(
                  name: product.name,
                  nameEn: product.nameEn,
                  locale: _suggestionLocale(widget.controller.text),
                );
                return ListTile(
                  dense: true,
                  title: Text(
                    displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${product.category} · '
                    '${product.caloriesPer100g.toStringAsFixed(0)} ккал/100 г',
                  ),
                  onTap: () {
                    _selectedDisplayText = displayName;
                    widget.onProductSelected?.call(product);
                    widget.controller.text = displayName;
                    widget.controller.selection = TextSelection.collapsed(
                      offset: widget.controller.text.length,
                    );
                    _debounce?.cancel();
                    _searchToken++;
                    setState(() {
                      _matches = const [];
                      _loading = false;
                    });
                    FocusScope.of(context).unfocus();
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}
