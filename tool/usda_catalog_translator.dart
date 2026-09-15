import 'dart:io';

import 'package:args/args.dart';

import 'src/deepl_translation_client.dart';
import 'src/usda_translation_pipeline.dart';

const defaultOutputDirectory = '../usda_source/translation_ru';
const defaultCacheFile = '../usda_source/translation_ru/translation_cache.json';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption(
      'input',
      defaultsTo: 'build/usda_catalog_2026_04/food_products_en.json',
    )
    ..addOption('output-dir', defaultsTo: defaultOutputDirectory)
    ..addOption('cache-file', defaultsTo: defaultCacheFile)
    ..addFlag('dry-run', negatable: false)
    ..addFlag('check-usage', negatable: false)
    ..addOption('limit')
    ..addFlag('help', abbr: 'h', negatable: false);
  final options = parser.parse(arguments);
  if (options['help'] as bool) {
    stdout.writeln(parser.usage);
    return;
  }
  final limitText = options['limit'] as String?;
  final limit = limitText == null ? null : int.tryParse(limitText);
  if (limitText != null && (limit == null || limit <= 0)) {
    stderr.writeln('--limit must be a positive integer.');
    exitCode = 64;
    return;
  }
  final transport = HttpTranslationTransport();
  try {
    final pipeline = UsdaTranslationPipeline(
      client: DeepLTranslationClient(
        transport: transport,
        authKey: Platform.environment['DEEPL_AUTH_KEY'],
      ),
    );
    if (options['check-usage'] as bool) {
      final usage = await pipeline.client.getUsage();
      stdout.writeln('used characters: ${usage.characterCount}');
      stdout.writeln('available characters: ${usage.characterLimit}');
      stdout.writeln('remaining characters: ${usage.remainingCharacters}');
      return;
    }
    final summary = await pipeline.run(
      input: File(options['input'] as String),
      outputDirectory: Directory(options['output-dir'] as String),
      cacheFile: File(options['cache-file'] as String),
      dryRun: options['dry-run'] as bool,
      limit: limit,
    );
    stdout.writeln('records: ${summary.records}');
    stdout.writeln('unique names: ${summary.uniqueNames}');
    stdout.writeln('unique categories: ${summary.uniqueCategories}');
    stdout.writeln('characters: ${summary.characters}');
    stdout.writeln('batches: ${summary.batches}');
  } finally {
    transport.close();
  }
}
