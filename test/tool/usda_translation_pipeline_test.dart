import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/usda_catalog_translator.dart' as translator_cli;
import '../../tool/src/deepl_translation_client.dart';
import '../../tool/src/translation_cache.dart';
import '../../tool/src/usda_translation_pipeline.dart';

void main() {
  final temporaryDirectories = <Directory>[];

  tearDown(() async {
    for (final directory in temporaryDirectories) {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    }
    temporaryDirectories.clear();
  });

  group('DeepL client', () {
    test('parses usage and computes remaining characters', () async {
      final transport = FakeTransport(
        const [],
        usageResponse: const TranslationHttpResponse(
          200,
          '{"character_count":120,"character_limit":1000}',
        ),
      );
      final usage = await DeepLTranslationClient(
        transport: transport,
        authKey: 'secret',
      ).getUsage();
      expect(usage.characterCount, 120);
      expect(usage.characterLimit, 1000);
      expect(usage.remainingCharacters, 880);
      expect(transport.usageRequests, 1);
      expect(transport.translationRequests, 0);
    });

    test('reports usage HTTP errors without translating', () async {
      final transport = FakeTransport(
        const [],
        usageResponse: const TranslationHttpResponse(403, ''),
      );
      await expectLater(
        DeepLTranslationClient(
          transport: transport,
          authKey: 'secret',
        ).getUsage(),
        throwsA(isA<StateError>()),
      );
      expect(transport.usageRequests, 1);
      expect(transport.translationRequests, 0);
    });

    test('retries bounded request timeouts', () async {
      final transport = TimeoutTransport();
      await expectLater(
        DeepLTranslationClient(
          transport: transport,
          authKey: 'secret',
          maxAttempts: 2,
          delay: Duration.zero,
          requestTimeout: const Duration(milliseconds: 1),
        ).translate(['Apple']),
        throwsA(isA<StateError>()),
      );
      expect(transport.postRequests, 2);
    });

    test('retries 429 and 5xx without exposing the key', () async {
      final transport = FakeTransport([
        const TranslationHttpResponse(429, '', headers: {'Retry-After': '0'}),
        const TranslationHttpResponse(503, ''),
        const TranslationHttpResponse(
          200,
          '{"translations":[{"text":"яблоко"}]}',
        ),
      ]);
      final client = DeepLTranslationClient(
        transport: transport,
        authKey: 'SECRET',
        delay: Duration.zero,
      );
      expect(await client.translate(['Apple']), ['яблоко']);
      expect(transport.requests, 3);
      expect(transport.lastHeaders!['Authorization'], 'DeepL-Auth-Key SECRET');
    });

    for (final status in [400, 403, 456]) {
      test('stops immediately for $status', () async {
        final transport = FakeTransport([TranslationHttpResponse(status, '')]);
        await expectLater(
          DeepLTranslationClient(
            transport: transport,
            authKey: 'secret',
          ).translate(['Apple']),
          throwsA(isA<StateError>()),
        );
        expect(transport.requests, 1);
      });
    }

    test('validates response count and empty translations', () async {
      for (final body in [
        '{"translations":[]}',
        '{"translations":[{"text":""}]}',
      ]) {
        final client = DeepLTranslationClient(
          transport: FakeTransport([TranslationHttpResponse(200, body)]),
          authKey: 'secret',
        );
        await expectLater(
          client.translate(['Apple']),
          throwsA(isA<StateError>()),
        );
      }
    });

    test('does not put the secret in errors', () async {
      final client = DeepLTranslationClient(
        transport: FakeTransport([const TranslationHttpResponse(400, '')]),
        authKey: 'DO_NOT_LOG',
      );
      try {
        await client.translate(['Apple']);
      } catch (error) {
        expect(error.toString(), isNot(contains('DO_NOT_LOG')));
      }
    });
  });

  group('pipeline', () {
    test('dry-run needs no key and no network', () async {
      final input = await _catalog(
        List.generate(3, (index) => _record(index, 'Food $index', 'Produce')),
        temporaryDirectories,
      );
      final transport = FakeTransport(const []);
      final output = await _temporaryDirectory(
        'translation_dry_run_',
        temporaryDirectories,
      );
      final summary =
          await UsdaTranslationPipeline(
            client: DeepLTranslationClient(transport: transport),
          ).run(
            input: input,
            outputDirectory: output,
            cacheFile: File('${input.path}.cache'),
            dryRun: true,
          );
      expect(summary.records, 3);
      expect(summary.uniqueNames, 3);
      expect(summary.uniqueCategories, 1);
      expect(summary.characters, 25);
      expect(transport.requests, 0);
      expect(transport.usageRequests, 0);
      expect(transport.translationRequests, 0);
    });

    test('counts unique names and categories once', () async {
      final input = await _catalog([
        _record(1, 'Apple', 'Apple'),
        _record(2, 'Pear', 'Apple'),
      ], temporaryDirectories);
      final transport = FakeTransport([]);
      final summary =
          await UsdaTranslationPipeline(
            client: DeepLTranslationClient(
              transport: transport,
              authKey: 'secret',
              delay: Duration.zero,
            ),
          ).run(
            input: input,
            outputDirectory: await _temporaryDirectory(
              'unique_',
              temporaryDirectories,
            ),
            cacheFile: File('${input.path}.cache'),
            dryRun: true,
          );
      expect(summary.characters, 9);
      expect(summary.batches, 1);
    });

    test('checks quota before the first translation request', () async {
      final input = await _catalog([
        _record(1, 'Apple', 'Produce'),
      ], temporaryDirectories);
      final transport = FakeTransport(
        const [],
        usageResponse: const TranslationHttpResponse(
          200,
          '{"character_count":999,"character_limit":1000}',
        ),
      );
      await expectLater(
        UsdaTranslationPipeline(
          client: DeepLTranslationClient(
            transport: transport,
            authKey: 'secret',
          ),
        ).run(
          input: input,
          outputDirectory: await _temporaryDirectory(
            'quota_',
            temporaryDirectories,
          ),
          cacheFile: File('${input.path}.cache'),
        ),
        throwsA(isA<StateError>()),
      );
      expect(transport.usageRequests, 1);
      expect(transport.translationRequests, 0);
    });

    test('translates shared name and category once and caches both', () async {
      final input = await _catalog([
        _record(1, 'Apple', 'Apple'),
      ], temporaryDirectories);
      final output = await _temporaryDirectory('shared_', temporaryDirectories);
      final transport = FakeTransport([]);
      await UsdaTranslationPipeline(
        client: DeepLTranslationClient(transport: transport, authKey: 'secret'),
      ).run(
        input: input,
        outputDirectory: output,
        cacheFile: File('${output.path}/cache.json'),
      );
      expect(transport.translationRequests, 1);
      final cache = jsonDecode(
        await File('${output.path}/cache.json').readAsString(),
      ) as Map<String, dynamic>;
      expect((cache['names'] as Map)['Apple'], 'Перевод');
      expect((cache['categories'] as Map)['Apple'], 'Перевод');
    });

    test('rejects non-positive limits before network or output', () async {
      final input = await _catalog([
        _record(1, 'Apple', 'Produce'),
      ], temporaryDirectories);
      final output = await _temporaryDirectory('limit_', temporaryDirectories);
      for (final limit in [0, -1]) {
        await expectLater(
          UsdaTranslationPipeline(
            client: DeepLTranslationClient(
              transport: FakeTransport([]),
              authKey: 'secret',
            ),
          ).run(
            input: input,
            outputDirectory: output,
            cacheFile: File('${output.path}/cache.json'),
            limit: limit,
          ),
          throwsA(isA<ArgumentError>()),
        );
      }
      expect(await Directory(output.path).list().toList(), isEmpty);
    });

    test('uses external default output and cache paths', () {
      expect(
        translator_cli.defaultOutputDirectory,
        '../usda_source/translation_ru',
      );
      expect(
        translator_cli.defaultCacheFile,
        '../usda_source/translation_ru/translation_cache.json',
      );
    });

    test('enforces 50 texts and 4000 source characters', () async {
      final records = List.generate(
        70,
        (index) => _record(index, 'x' * 100, 'Category $index'),
      );
      final input = await _catalog(records, temporaryDirectories);
      final transport = FakeTransport([]);
      final pipeline = UsdaTranslationPipeline(
        client: DeepLTranslationClient(
          transport: transport,
          authKey: 'secret',
          delay: Duration.zero,
        ),
      );
      await pipeline.run(
        input: input,
        outputDirectory: await _temporaryDirectory(
          'translation_out_',
          temporaryDirectories,
        ),
        cacheFile: File('${input.path}.cache'),
      );
      expect(
        transport.bodies.every(
          (body) => (jsonDecode(body)['text'] as List).length <= 50,
        ),
        isTrue,
      );
      expect(
        transport.bodies.every(
          (body) =>
              (jsonDecode(body)['text'] as List).fold<int>(
                0,
                (sum, value) => sum + (value as String).length,
              ) <=
              4000,
        ),
        isTrue,
      );
    });

    test(
      'restores cache and checkpoints after each successful batch',
      () async {
        final input = await _catalog(
          List.generate(
            55,
            (index) => _record(index, 'Food $index', 'Produce'),
          ),
          temporaryDirectories,
        );
        final output = await _temporaryDirectory(
          'translation_out_',
          temporaryDirectories,
        );
        final cacheFile = File('${output.path}/cache.json');
        final transport = FakeTransport([], failAfter: 1);
        await expectLater(
          UsdaTranslationPipeline(
            client: DeepLTranslationClient(
              transport: transport,
              authKey: 'secret',
              delay: Duration.zero,
            ),
          ).run(input: input, outputDirectory: output, cacheFile: cacheFile),
          throwsA(isA<StateError>()),
        );
        expect(cacheFile.existsSync(), isTrue);
        final cache =
            jsonDecode(await cacheFile.readAsString()) as Map<String, dynamic>;
        expect((cache['names'] as Map).isNotEmpty, isTrue);
        final before = transport.requests;
        final resumedTransport = FakeTransport([]);
        await UsdaTranslationPipeline(
          client: DeepLTranslationClient(
            transport: resumedTransport,
            authKey: 'secret',
            delay: Duration.zero,
          ),
        ).run(input: input, outputDirectory: output, cacheFile: cacheFile);
        expect(before, greaterThan(0));
        expect(resumedTransport.requests, greaterThan(0));
      },
    );

    test('rejects cache hash mismatch and output in assets/data', () async {
      final input = await _catalog([
        _record(1, 'Apple', 'Produce'),
      ], temporaryDirectories);
      final output = await _temporaryDirectory(
        'translation_out_',
        temporaryDirectories,
      );
      final cache = File('${output.path}/cache.json');
      await TranslationCache(sourceSha256: 'wrong').saveAtomic(cache);
      await expectLater(
        UsdaTranslationPipeline(
          client: DeepLTranslationClient(
            transport: FakeTransport([]),
            authKey: 'secret',
          ),
        ).run(input: input, outputDirectory: output, cacheFile: cache),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        UsdaTranslationPipeline(
          client: DeepLTranslationClient(transport: FakeTransport([])),
        ).run(
          input: input,
          outputDirectory: Directory('assets/data/generated'),
          cacheFile: cache,
          dryRun: true,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('records Russian collisions without removing records', () async {
      final input = await _catalog([
        _record(1, 'Apple', 'Produce'),
        _record(2, 'Pear', 'Produce'),
      ], temporaryDirectories);
      final output = await _temporaryDirectory(
        'translation_out_',
        temporaryDirectories,
      );
      final transport = FakeTransport([], translation: 'фрукт');
      final summary =
          await UsdaTranslationPipeline(
            client: DeepLTranslationClient(
              transport: transport,
              authKey: 'secret',
            ),
          ).run(
            input: input,
            outputDirectory: output,
            cacheFile: File('${output.path}/cache.json'),
          );
      expect(summary.report['russianNameCollisions'], isNotEmpty);
      final products = jsonDecode(
        await File('${output.path}/food_products_ru.json').readAsString(),
      ) as List;
      expect(products, hasLength(2));
    });
  });
}

class FakeTransport implements TranslationHttpTransport {
  FakeTransport(
    this.responses, {
    this.failAfter,
    this.translation = 'Перевод',
    this.usageResponse = const TranslationHttpResponse(
      200,
      '{"character_count":0,"character_limit":1000000}',
    ),
  });
  final List<TranslationHttpResponse> responses;
  final int? failAfter;
  final String translation;
  final TranslationHttpResponse usageResponse;
  int requests = 0;
  int usageRequests = 0;
  int translationRequests = 0;
  final bodies = <String>[];
  Map<String, String>? lastHeaders;

  @override
  Future<TranslationHttpResponse> post(
    Uri uri, {
    required Map<String, String> headers,
    required String body,
  }) async {
    requests++;
    translationRequests++;
    bodies.add(body);
    lastHeaders = headers;
    if (failAfter != null && requests > failAfter!) {
      throw StateError('fake batch failure');
    }
    if (responses.isNotEmpty) return responses.removeAt(0);
    final texts = (jsonDecode(body)['text'] as List).cast<String>();
    return TranslationHttpResponse(
      200,
      jsonEncode({
        'translations': texts.map((_) => {'text': translation}).toList(),
      }),
    );
  }

  @override
  Future<TranslationHttpResponse> get(
    Uri uri, {
    required Map<String, String> headers,
  }) async {
    usageRequests++;
    return usageResponse;
  }
}

class TimeoutTransport implements TranslationHttpTransport {
  int postRequests = 0;
  final _neverCompletes = Completer<TranslationHttpResponse>();

  @override
  Future<TranslationHttpResponse> post(
    Uri uri, {
    required Map<String, String> headers,
    required String body,
  }) {
    postRequests++;
    return _neverCompletes.future;
  }

  @override
  Future<TranslationHttpResponse> get(
    Uri uri, {
    required Map<String, String> headers,
  }) => Future<TranslationHttpResponse>.value(
    const TranslationHttpResponse(500, ''),
  );
}

Future<File> _catalog(
  List<Map<String, dynamic>> records,
  List<Directory> temporaryDirectories,
) async {
  final directory = await _temporaryDirectory(
    'translation_input_',
    temporaryDirectories,
  );
  final file = File('${directory.path}/food_products_en.json');
  await file.writeAsString(jsonEncode(records));
  return file;
}

Future<Directory> _temporaryDirectory(
  String prefix,
  List<Directory> temporaryDirectories,
) async {
  final directory = await Directory.systemTemp.createTemp(prefix);
  temporaryDirectories.add(directory);
  return directory;
}

Map<String, dynamic> _record(int id, String name, String category) => {
  'fdcId': id,
  'descriptionEn': name,
  'dataType': 'foundation_food',
  'usdaCategory': category,
};
