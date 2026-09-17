import 'dart:async';

import 'package:flutter/material.dart';

import '../database/app_database.dart';

/// Provides local suggestions while leaving the text field editable.
class CatalogProductPicker extends StatefulWidget {
  const CatalogProductPicker({
    super.key,
    required this.database,
    required this.catalogReady,
    required this.controller,
  });

  final AppDatabase database;
  final Future<void> catalogReady;
  final TextEditingController controller;

  @override
  State<CatalogProductPicker> createState() => _CatalogProductPickerState();
}

class _CatalogProductPickerState extends State<CatalogProductPicker> {
  Timer? _debounce;
  int _searchToken = 0;
  bool _ready = false;
  bool _loading = false;
  String? _error;
  List<FoodProduct> _matches = const [];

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
        final found = await widget.database.searchFoodProducts(query);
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
          decoration: const InputDecoration(
            labelText: 'Продукт',
            hintText: 'Например: яйца или яблоко',
            border: OutlineInputBorder(),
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
                return ListTile(
                  dense: true,
                  title: Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${product.category} · '
                    '${product.caloriesPer100g.toStringAsFixed(0)} ккал/100 г',
                  ),
                  onTap: () {
                    widget.controller.text = product.name;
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
