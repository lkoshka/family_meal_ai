import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/usda_catalog_curator.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('curator_test_');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('normalizes Unicode whitespace without changing source strings', () {
    expect(normalizeCatalogText('  Äpfel\u00A0  RAW  '), 'äpfel raw');
  });

  test('selects foundation, then energy, then larger fdcId', () async {
    final input = await _writeInput(root, [
      _record(10, 'Same', 'sr_legacy_food', 2048),
      _record(11, ' same ', 'foundation_food', 1008),
      _record(12, 'SAME', 'foundation_food', 2048),
    ]);
    final result = await UsdaCatalogCurator().curate(
      input: input,
      outputDirectory: Directory('${root.path}/out'),
    );
    expect(result.englishDuplicates.single['recommendedFdcId'], 12);
    expect(result.englishDuplicates.single['records'], hasLength(3));
    expect(
      (jsonDecode(await input.readAsString()) as List)[1]['descriptionEn'],
      ' same ',
    );
  });

  test('classifies inherited and translation-created collisions', () async {
    final result = await UsdaCatalogCurator().curate(
      input: await _writeInput(root, [
        _record(1, 'Same', 'foundation_food', 2048, ru: 'Фрукт'),
        _record(2, ' same ', 'sr_legacy_food', 1008, ru: 'фрукт'),
        _record(3, 'Same', 'foundation_food', 2048, ru: 'фрукт'),
      ]),
      outputDirectory: Directory('${root.path}/out'),
    );
    expect(result.inheritedCollisionGroups, 1);
    expect(result.translationCreatedCollisionGroups, 0);
    expect(result.russianCollisions, hasLength(3));
  });

  test(
    'keeps translation-created override rows and no duplicate sample ids',
    () async {
      final result = await UsdaCatalogCurator().curate(
        input: await _writeInput(root, [
          _record(1, 'Apple', 'foundation_food', 2048, ru: 'Фрукт'),
          _record(2, 'Pear', 'foundation_food', 2048, ru: 'фрукт'),
        ]),
        outputDirectory: Directory('${root.path}/out'),
      );
      expect(result.translationCreatedCollisionGroups, 1);
      expect(result.overrideTemplate, hasLength(2));
      expect(
        result.sample.map((row) => row['fdcId']).toSet(),
        hasLength(result.sample.length),
      );
    },
  );

  test('writes UTF-8 BOM CSV and all reports atomically', () async {
    final output = Directory('${root.path}/out');
    final curator = UsdaCatalogCurator();
    final result = await curator.curate(
      input: await _writeInput(root, [
        _record(1, 'Apple', 'foundation_food', 2048),
      ]),
      outputDirectory: output,
    );
    final files = await curator.writeReports(
      outputDirectory: output,
      result: result,
    );
    final csv = File(files['translation_quality_sample.csv']!);
    expect((await csv.readAsBytes()).take(3), [0xEF, 0xBB, 0xBF]);
    expect(File('${csv.path}.tmp').existsSync(), isFalse);
    expect(File(files['curation_summary.json']!).existsSync(), isTrue);
  });

  test('rejects assets/data output', () async {
    expect(
      () => UsdaCatalogCurator().curate(
        input: File('missing.json'),
        outputDirectory: Directory('assets/data/review'),
      ),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('is stable when input order changes', () async {
    final rows = [
      _record(2, 'Same', 'sr_legacy_food', 1008),
      _record(1, ' same ', 'foundation_food', 2048),
    ];
    final first = await UsdaCatalogCurator().curate(
      input: await _writeInput(root, rows),
      outputDirectory: Directory('${root.path}/one'),
    );
    final second = await UsdaCatalogCurator().curate(
      input: await _writeInput(root, rows.reversed.toList()),
      outputDirectory: Directory('${root.path}/two'),
    );
    expect(
      jsonEncode(first.englishDuplicates),
      jsonEncode(second.englishDuplicates),
    );
    expect(jsonEncode(first.sample), jsonEncode(second.sample));
  });
}

Future<File> _writeInput(
  Directory root,
  List<Map<String, dynamic>> rows,
) async {
  final file = File(
    '${root.path}/${DateTime.now().microsecondsSinceEpoch}.json',
  );
  await file.writeAsString(jsonEncode(rows));
  return file;
}

Map<String, dynamic> _record(
  int id,
  String name,
  String type,
  int energy, {
  String ru = 'Перевод',
}) => {
  'fdcId': id,
  'dataType': type,
  'descriptionEn': name,
  'descriptionRu': ru,
  'usdaCategory': 'Produce',
  'caloriesPer100g': 1,
  'proteinPer100g': 2,
  'fatPer100g': 3,
  'carbsPer100g': 4,
  'energyNutrientId': energy,
};
