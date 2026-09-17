import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:crypto/crypto.dart';

Future<void> main(List<String> arguments) async {
  final options = (ArgParser()
        ..addOption('input', help: 'Reviewed food_products_ru.corrected.json')
        ..addOption('output-dir', defaultsTo: 'build/usda_runtime_catalog'))
      .parse(arguments);
  final inputPath = options['input'] as String?;
  if (inputPath == null) {
    throw ArgumentError('Provide --input with the reviewed USDA JSON path.');
  }
  final inputBytes = await File(inputPath).readAsBytes();
  final sourceHash = sha256.convert(inputBytes).toString();
  final source = jsonDecode(utf8.decode(inputBytes)) as List<dynamic>;
  final local = jsonDecode(
    await File('assets/data/food_products.json').readAsString(),
  ) as List<dynamic>;
  final reservedNames = <String>{};
  final reservedIds = <String>{};
  for (final item in local) {
    final product = item as Map<String, dynamic>;
    reservedNames.add(_normalize(product['name'] as String));
    final sourceId = product['sourceId'] as String?;
    if (sourceId != null) {
      reservedIds.add('${product['source']}:$sourceId');
    }
  }

  final accepted = <Map<String, dynamic>>[];
  final counts = <String, int>{};
  final ids = <int>{};
  for (final value in source) {
    final food = value as Map<String, dynamic>;
    final id = food['fdcId'] as int;
    if (!ids.add(id)) {
      throw FormatException('Repeated USDA fdcId: $id');
    }
    final kind = food['dataType'] as String;
    final productSource = switch (kind) {
      'foundation_food' => 'usda_foundation',
      'sr_legacy_food' => 'usda_sr_legacy',
      _ => throw FormatException('Unsupported dataType: $kind'),
    };
    final name = (food['descriptionRu'] as String).trim();
    final en = (food['descriptionEn'] as String).trim();
    if (name.isEmpty || en.isEmpty) {
      throw FormatException('Missing name for USDA fdcId: $id');
    }
    for (final key in [
      'caloriesPer100g',
      'proteinPer100g',
      'fatPer100g',
      'carbsPer100g',
    ]) {
      final number = food[key] as num?;
      if (number == null || !number.isFinite || number < 0) {
        throw FormatException('Invalid $key for USDA fdcId: $id');
      }
    }
    if (reservedIds.contains('$productSource:$id')) {
      continue;
    }
    final normalized = _normalize(name);
    counts[normalized] = (counts[normalized] ?? 0) + 1;
    accepted.add(food);
  }
  accepted.sort((a, b) =>
      (a['fdcId'] as int).compareTo(b['fdcId'] as int));
  final usedNames = {...reservedNames};
  final runtime = <Map<String, dynamic>>[];
  for (final food in accepted) {
    final id = food['fdcId'] as int;
    final translated = (food['descriptionRu'] as String).trim();
    var name = translated;
    if (reservedNames.contains(_normalize(name)) ||
        counts[_normalize(name)]! > 1) {
      name = '$translated (USDA $id)';
    }
    if (!usedNames.add(_normalize(name))) {
      throw FormatException('Repeated runtime name: $name');
    }
    final descriptionEn = (food['descriptionEn'] as String).trim();
    runtime.add({
      'name': name,
      'nameEn': descriptionEn,
      'aliases': <Map<String, String>>[],
      'state': _state(descriptionEn),
      'caloriesPer100g': food['caloriesPer100g'],
      'proteinPer100g': food['proteinPer100g'],
      'fatPer100g': food['fatPer100g'],
      'carbsPer100g': food['carbsPer100g'],
      'gramsPerMl': null,
      'category': food['usdaCategoryRu'] as String,
      'source': food['dataType'] == 'foundation_food'
          ? 'usda_foundation'
          : 'usda_sr_legacy',
      'sourceId': '$id',
    });
  }

  final outputDir = Directory(options['output-dir'] as String);
  await outputDir.create(recursive: true);
  final catalogBytes = utf8.encode('${jsonEncode(runtime)}\n');
  final manifest = {
    'catalogVersion': 'usda-ru-reviewed-${sourceHash.substring(0, 12)}',
    'source': 'usda_offline_reviewed',
    'sourceHash': 'sha256:${sha256.convert(catalogBytes)}',
    'inputSha256': sourceHash,
    'productCount': runtime.length,
  };
  await File('${outputDir.path}${Platform.pathSeparator}usda_food_products.json')
      .writeAsBytes(catalogBytes);
  await File('${outputDir.path}${Platform.pathSeparator}usda_catalog_manifest.json')
      .writeAsString('${jsonEncode(manifest)}\n');
  stdout.writeln('USDA products: ${runtime.length}; source SHA-256: $sourceHash');
}

String _normalize(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String _state(String description) {
  final lower = description.toLowerCase();
  if (RegExp(r'\braw\b').hasMatch(lower)) {
    return 'raw';
  }
  if (RegExp(r'\b(cooked|boiled|fried|roasted|baked|braised|grilled)\b')
      .hasMatch(lower)) {
    return 'cooked';
  }
  if (RegExp(r'\b(dry|dried|uncooked|unprepared)\b').hasMatch(lower)) {
    return 'dry';
  }
  if (RegExp(r'\bfrozen\b').hasMatch(lower)) {
    return 'frozen';
  }
  return 'unspecified';
}
