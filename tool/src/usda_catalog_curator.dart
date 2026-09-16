import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

String normalizeCatalogText(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

class CatalogCurationResult {
  CatalogCurationResult({
    required this.records,
    required this.englishDuplicates,
    required this.russianCollisions,
    required this.overrideTemplate,
    required this.sample,
    required this.inputSha256,
  });

  final int records;
  final List<Map<String, dynamic>> englishDuplicates;
  final List<Map<String, dynamic>> russianCollisions;
  final List<Map<String, dynamic>> overrideTemplate;
  final List<Map<String, dynamic>> sample;
  final String inputSha256;

  int get englishDuplicateRecords => englishDuplicates.fold<int>(
    0,
    (total, group) => total + (group['records'] as List).length,
  );

  int get russianCollisionGroups => _groupCount(russianCollisions);
  int get inheritedCollisionGroups => _classifiedCount('inheritedFromEnglish');
  int get translationCreatedCollisionGroups =>
      _classifiedCount('createdByTranslation');

  int _groupCount(List<Map<String, dynamic>> rows) =>
      rows.map((row) => row['collisionGroup']).toSet().length;

  int _classifiedCount(String value) => russianCollisions
      .where((row) => row['classification'] == value)
      .map((row) => row['collisionGroup'])
      .toSet()
      .length;
}

class UsdaCatalogCurator {
  Future<CatalogCurationResult> curate({
    required File input,
    required Directory outputDirectory,
  }) async {
    _validateOutput(outputDirectory);
    final bytes = await input.readAsBytes();
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! List) {
      throw const FormatException('Catalog must be a JSON array.');
    }
    final records = decoded
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    final englishGroups = _groups(records, 'descriptionEn');
    final russianGroups = _groups(records, 'descriptionRu');
    final englishDuplicates =
        englishGroups.entries
            .where((entry) => entry.value.length > 1)
            .map((entry) => _englishDuplicate(entry.key, entry.value))
            .toList()
          ..sort(_compareGroup);
    final russianCollisions = <Map<String, dynamic>>[];
    final translationCreatedKeys = <String>[];
    final sortedRussianGroups = russianGroups.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    for (final entry in sortedRussianGroups) {
      if (entry.value.length < 2) continue;
      final englishNamesInRussianGroup = <String, int>{};
      for (final record in entry.value) {
        final english = normalizeCatalogText(
          record['descriptionEn'] as String? ?? '',
        );
        englishNamesInRussianGroup[english] =
            (englishNamesInRussianGroup[english] ?? 0) + 1;
      }
      final inherited = englishNamesInRussianGroup.length == 1;
      final classification = inherited
          ? 'inheritedFromEnglish'
          : 'createdByTranslation';
      if (!inherited) translationCreatedKeys.add(entry.key);
      final sortedRecords = [...entry.value]..sort(_compareRecord);
      for (final record in sortedRecords) {
        russianCollisions.add({
          'collisionGroup': entry.key,
          'classification': classification,
          ..._reviewRecord(record),
        });
      }
    }
    final createdGroups = translationCreatedKeys.toSet();
    final overrideTemplate =
        russianCollisions
            .where((row) => createdGroups.contains(row['collisionGroup']))
            .map(
              (row) => {
                'fdcId': row['fdcId'],
                'descriptionEn': row['descriptionEn'],
                'currentDescriptionRu': row['descriptionRu'],
                'correctedDescriptionRu': '',
              },
            )
            .toList()
          ..sort((a, b) => (a['fdcId'] as int).compareTo(b['fdcId'] as int));
    final sample = _sample(records, translationCreatedKeys.toSet());
    return CatalogCurationResult(
      records: records.length,
      englishDuplicates: englishDuplicates,
      russianCollisions: russianCollisions,
      overrideTemplate: overrideTemplate,
      sample: sample,
      inputSha256: sha256.convert(bytes).toString(),
    );
  }

  Future<Map<String, String>> writeReports({
    required Directory outputDirectory,
    required CatalogCurationResult result,
  }) async {
    await outputDirectory.create(recursive: true);
    final files = <String, String>{};
    files['exact_english_duplicates.json'] = await _writeJson(
      outputDirectory,
      'exact_english_duplicates.json',
      result.englishDuplicates,
    );
    files['translation_collisions.json'] = await _writeJson(
      outputDirectory,
      'translation_collisions.json',
      result.russianCollisions,
    );
    files['translation_override_template.json'] = await _writeJson(
      outputDirectory,
      'translation_override_template.json',
      result.overrideTemplate,
    );
    files['translation_quality_sample.csv'] = await _writeCsv(
      outputDirectory,
      result.sample,
    );
    final summary = {
      'inputRecords': result.records,
      'englishDuplicateGroups': result.englishDuplicates.length,
      'englishDuplicateRecords': result.englishDuplicateRecords,
      'totalRussianCollisionGroups': result.russianCollisionGroups,
      'inheritedFromEnglish': result.inheritedCollisionGroups,
      'createdByTranslation': result.translationCreatedCollisionGroups,
      'qualitySampleRows': result.sample.length,
      'inputSha256': result.inputSha256,
      'reportSha256': <String, String>{},
    };
    for (final entry in files.entries) {
      (summary['reportSha256'] as Map<String, String>)[entry.key] =
          await _fileSha256(File(entry.value));
    }
    final summaryPath = await _writeJson(
      outputDirectory,
      'curation_summary.json',
      summary,
    );
    files['curation_summary.json'] = summaryPath;
    return files;
  }

  Map<String, List<Map<String, dynamic>>> _groups(
    List<Map<String, dynamic>> records,
    String field,
  ) {
    final result = <String, List<Map<String, dynamic>>>{};
    for (final record in records) {
      final value = record[field];
      if (value is String && value.isNotEmpty) {
        result.putIfAbsent(normalizeCatalogText(value), () => []).add(record);
      }
    }
    return result;
  }

  Map<String, dynamic> _englishDuplicate(
    String normalized,
    List<Map<String, dynamic>> records,
  ) {
    final sorted = [...records]..sort(_compareRecommendation);
    final recommended = sorted.first;
    return {
      'normalizedDescriptionEn': normalized,
      'recommendedFdcId': recommended['fdcId'],
      'recommendationReason': _recommendationReason(recommended),
      'records': records.map(_reviewRecord).toList()..sort(_compareRecord),
    };
  }

  int _compareRecommendation(Map<String, dynamic> a, Map<String, dynamic> b) {
    final foundation = _dataTypeRank(b) - _dataTypeRank(a);
    if (foundation != 0) return foundation;
    final energy = _energyRank(b) - _energyRank(a);
    if (energy != 0) return energy;
    return (b['fdcId'] as int).compareTo(a['fdcId'] as int);
  }

  int _dataTypeRank(Map<String, dynamic> record) =>
      record['dataType'] == 'foundation_food' ? 1 : 0;

  int _energyRank(Map<String, dynamic> record) {
    switch (record['energyNutrientId']) {
      case 2048:
        return 3;
      case 2047:
        return 2;
      case 1008:
        return 1;
      default:
        return 0;
    }
  }

  String _recommendationReason(Map<String, dynamic> record) =>
      'foundation_food priority=${_dataTypeRank(record)}, energyNutrientId=${record['energyNutrientId']}, fdcId=${record['fdcId']}';

  Map<String, dynamic> _reviewRecord(Map<String, dynamic> record) => {
    'fdcId': record['fdcId'],
    'dataType': record['dataType'],
    'descriptionEn': record['descriptionEn'],
    'descriptionRu': record['descriptionRu'],
    'usdaCategory': record['usdaCategory'],
    'caloriesPer100g': record['caloriesPer100g'],
    'proteinPer100g': record['proteinPer100g'],
    'fatPer100g': record['fatPer100g'],
    'carbsPer100g': record['carbsPer100g'],
    'energyNutrientId': record['energyNutrientId'],
  };

  List<Map<String, dynamic>> _sample(
    List<Map<String, dynamic>> records,
    Set<String> translationCreated,
  ) {
    final selected = <int, Map<String, dynamic>>{};
    void add(Map<String, dynamic> record) =>
        selected[record['fdcId'] as int] = record;
    final byCategory = <String, List<Map<String, dynamic>>>{};
    for (final record in records) {
      byCategory
          .putIfAbsent(record['usdaCategory'] as String? ?? '', () => [])
          .add(record);
    }
    for (final category in byCategory.keys.toList()..sort()) {
      final categoryRecords = [...byCategory[category]!]..sort(_compareRecord);
      for (final record in categoryRecords.take(5)) {
        add(record);
      }
    }
    final sorted = [...records]
      ..sort((a, b) {
        final length = (a['descriptionEn'] as String).length.compareTo(
          (b['descriptionEn'] as String).length,
        );
        return length == 0 ? _compareRecord(a, b) : length;
      });
    for (final record in sorted.take(10)) {
      add(record);
    }
    for (final record in sorted.reversed.take(10)) {
      add(record);
    }
    for (final record
        in records.where((r) => _containsWord(r, 'raw')).take(20)) {
      add(record);
    }
    for (final record
        in records.where((r) => _containsWord(r, 'cooked')).take(20)) {
      add(record);
    }
    for (final record in records.where(_isBrandLike).take(20)) {
      add(record);
    }
    for (final record in records) {
      final ru = normalizeCatalogText(record['descriptionRu'] as String? ?? '');
      if (translationCreated.contains(ru)) {
        add(record);
      }
    }
    final result = selected.values.toList()..sort(_compareRecord);
    return result
        .map(
          (record) => {
            'fdcId': record['fdcId'],
            'dataType': record['dataType'],
            'usdaCategory': record['usdaCategory'],
            'descriptionEn': record['descriptionEn'],
            'descriptionRu': record['descriptionRu'],
            'reviewStatus': '',
            'correctedDescriptionRu': '',
            'comment': '',
          },
        )
        .toList();
  }

  bool _containsWord(Map<String, dynamic> record, String word) => RegExp(
    r'\b' + word + r'\b',
    caseSensitive: false,
  ).hasMatch(record['descriptionEn'] as String? ?? '');

  bool _isBrandLike(Map<String, dynamic> record) => RegExp(
    r'\b(pillsbury|kellogg|post|campbell|mcdonald|burger king|kfc|kraft|quaker|nestle|tyson|heinz|nabisco|oreo|pepsi|gatorade|hormel|starbucks)\b',
    caseSensitive: false,
  ).hasMatch(record['descriptionEn'] as String? ?? '');

  int _compareRecord(Map<String, dynamic> a, Map<String, dynamic> b) =>
      (a['fdcId'] as int).compareTo(b['fdcId'] as int);

  int _compareGroup(Map<String, dynamic> a, Map<String, dynamic> b) =>
      (a['normalizedDescriptionEn'] as String).compareTo(
        b['normalizedDescriptionEn'] as String,
      );

  Future<String> _writeJson(
    Directory directory,
    String name,
    Object value,
  ) async {
    final file = File('${directory.path}${Platform.pathSeparator}$name');
    return _writeAtomic(
      file,
      '${const JsonEncoder.withIndent('  ').convert(value)}\n',
    );
  }

  Future<String> _writeCsv(
    Directory directory,
    List<Map<String, dynamic>> rows,
  ) async {
    const headers = [
      'fdcId',
      'dataType',
      'usdaCategory',
      'descriptionEn',
      'descriptionRu',
      'reviewStatus',
      'correctedDescriptionRu',
      'comment',
    ];
    String quote(Object? value) {
      final text = value?.toString() ?? '';
      return '"${text.replaceAll('"', '""')}"';
    }

    final buffer = StringBuffer('\uFEFF${headers.join(',')}\r\n');
    for (final row in rows) {
      buffer.writeln(headers.map((header) => quote(row[header])).join(','));
    }
    final file = File(
      '${directory.path}${Platform.pathSeparator}translation_quality_sample.csv',
    );
    return _writeAtomic(file, buffer.toString());
  }

  Future<String> _writeAtomic(File file, String content) async {
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(content, flush: true);
    await temporary.rename(file.path);
    return file.path;
  }

  Future<String> _fileSha256(File file) async =>
      sha256.convert(await file.readAsBytes()).toString();

  void _validateOutput(Directory output) {
    final parts = Uri.file(output.absolute.path).pathSegments
        .map((part) => part.toLowerCase())
        .toList();
    for (var i = 0; i + 1 < parts.length; i++) {
      if (parts[i] == 'assets' && parts[i + 1] == 'data') {
        throw ArgumentError('output-dir must not be inside assets/data.');
      }
    }
  }
}
