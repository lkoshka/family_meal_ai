import 'dart:io';

import 'package:args/args.dart';

import 'src/usda_catalog_curator.dart';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption(
      'input',
      defaultsTo: '../usda_source/translation_ru/food_products_ru.json',
    )
    ..addOption('output-dir', defaultsTo: '../usda_source/curation_review')
    ..addFlag('help', abbr: 'h', negatable: false);
  final options = parser.parse(arguments);
  if (options['help'] as bool) {
    stdout.writeln(parser.usage);
    return;
  }
  final result = await UsdaCatalogCurator().curate(
    input: File(options['input'] as String),
    outputDirectory: Directory(options['output-dir'] as String),
  );
  final files = await UsdaCatalogCurator().writeReports(
    outputDirectory: Directory(options['output-dir'] as String),
    result: result,
  );
  stdout.writeln('records: ${result.records}');
  stdout.writeln(
    'english duplicate groups: ${result.englishDuplicates.length}',
  );
  stdout.writeln(
    'english duplicate records: ${result.englishDuplicateRecords}',
  );
  stdout.writeln('russian collision groups: ${result.russianCollisionGroups}');
  stdout.writeln('inherited from English: ${result.inheritedCollisionGroups}');
  stdout.writeln(
    'created by translation: ${result.translationCreatedCollisionGroups}',
  );
  stdout.writeln('quality sample rows: ${result.sample.length}');
  for (final path in files.values) {
    stdout.writeln(path);
  }
}
