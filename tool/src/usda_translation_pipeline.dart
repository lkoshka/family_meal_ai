import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'deepl_translation_client.dart';
import 'translation_cache.dart';

class TranslationRunSummary {
  const TranslationRunSummary({
    required this.records,
    required this.uniqueNames,
    required this.uniqueCategories,
    required this.characters,
    required this.batches,
    this.report = const {},
  });
  final int records;
  final int uniqueNames;
  final int uniqueCategories;
  final int characters;
  final int batches;
  final Map<String, dynamic> report;
}

class UsdaTranslationPipeline {
  UsdaTranslationPipeline({required this.client, this.cache});
  final DeepLTranslationClient client;
  TranslationCache? cache;

  Future<TranslationRunSummary> run({
    required File input,
    required Directory outputDirectory,
    required File cacheFile,
    bool dryRun = false,
    int? limit,
  }) async {
    if (limit != null && limit <= 0) {
      throw ArgumentError.value(limit, 'limit', 'must be a positive integer.');
    }
    _validateOutput(outputDirectory);
    final bytes = await input.readAsBytes();
    final sha = sha256.convert(bytes).toString();
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! List) {
      throw const FormatException('USDA catalog must be a JSON array.');
    }
    final records = decoded
        .take(limit ?? decoded.length)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    final names = <String>{};
    final categories = <String>{};
    for (final record in records) {
      final name = record['descriptionEn'] as String?;
      final category = record['usdaCategory'] as String?;
      if (name != null && name.isNotEmpty) {
        names.add(name);
      }
      if (category != null && category.isNotEmpty) categories.add(category);
    }
    final uniqueTexts = <String>{...names, ...categories};
    final characters = uniqueTexts.fold<int>(
      0,
      (total, value) => total + value.length,
    );
    final batches = _batches(uniqueTexts.toList()).length;
    final summary = TranslationRunSummary(
      records: records.length,
      uniqueNames: names.length,
      uniqueCategories: categories.length,
      characters: characters,
      batches: batches,
    );
    if (dryRun) return summary;
    cache ??=
        await TranslationCache.load(cacheFile, sha) ??
        TranslationCache(sourceSha256: sha);
    if (cache!.sourceSha256 != sha) {
      throw StateError(
        'Translation cache source SHA-256 does not match the input catalog.',
      );
    }
    final pending = [...names, ...categories]
        .where(
          (value) =>
              (names.contains(value) && !cache!.names.containsKey(value)) ||
              (categories.contains(value) &&
                  !cache!.categories.containsKey(value)),
        )
        .toSet()
        .toList();
    if (pending.isNotEmpty) {
      final usage = await client.getUsage();
      final requiredCharacters = pending.fold<int>(
        0,
        (total, value) => total + value.length,
      );
      if (usage.remainingCharacters < requiredCharacters) {
        throw StateError(
          'DeepL quota is insufficient: ${usage.remainingCharacters} characters remain, $requiredCharacters required.',
        );
      }
    }
    for (final batch in _batches(pending)) {
      final translations = await client.translate(batch);
      for (var i = 0; i < batch.length; i++) {
        if (names.contains(batch[i])) {
          cache!.names[batch[i]] = translations[i];
        }
        if (categories.contains(batch[i])) {
          cache!.categories[batch[i]] = translations[i];
        }
      }
      await cache!.saveAtomic(cacheFile);
    }
    final output = <Map<String, dynamic>>[];
    final collisions = <String, List<int>>{};
    for (final record in records) {
      final copy = {...record};
      final name = record['descriptionEn'] as String?;
      final category = record['usdaCategory'] as String?;
      copy['descriptionRu'] = cache!.names[name] ?? '';
      copy['usdaCategoryRu'] = cache!.categories[category] ?? '';
      output.add(copy);
      final normalized = (copy['descriptionRu'] as String)
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'\s+'), ' ');
      if (normalized.isNotEmpty) {
        (collisions[normalized] ??= []).add(record['fdcId'] as int);
      }
    }
    await outputDirectory.create(recursive: true);
    await File(
      '${outputDirectory.path}${Platform.pathSeparator}food_products_ru.json',
    ).writeAsString('${const JsonEncoder.withIndent('  ').convert(output)}\n');
    final report = {
      'russianNameCollisions': collisions.entries
          .where((entry) => entry.value.length > 1)
          .map((entry) => {'normalizedName': entry.key, 'fdcIds': entry.value})
          .toList(),
    };
    await File(
      '${outputDirectory.path}${Platform.pathSeparator}translation_report.json',
    ).writeAsString('${const JsonEncoder.withIndent('  ').convert(report)}\n');
    return TranslationRunSummary(
      records: records.length,
      uniqueNames: names.length,
      uniqueCategories: categories.length,
      characters: characters,
      batches: batches,
      report: report,
    );
  }

  Iterable<List<String>> _batches(List<String> values) sync* {
    var batch = <String>[];
    var size = 0;
    for (final value in values) {
      if (batch.isNotEmpty &&
          (batch.length == 50 || size + value.length > 4000)) {
        yield batch;
        batch = [];
        size = 0;
      }
      batch.add(value);
      size += value.length;
    }
    if (batch.isNotEmpty) yield batch;
  }

  void _validateOutput(Directory output) {
    final components = Uri.file(output.absolute.path).pathSegments
        .map((value) => value.toLowerCase())
        .toList();
    for (var i = 0; i + 1 < components.length; i++) {
      if (components[i] == 'assets' && components[i + 1] == 'data') {
        throw ArgumentError('output-dir must not be inside assets/data.');
      }
    }
  }
}
