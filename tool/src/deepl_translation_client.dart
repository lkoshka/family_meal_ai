import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

const deeplFreeEndpoint = 'https://api-free.deepl.com/v2/translate';
const deeplUsageEndpoint = 'https://api-free.deepl.com/v2/usage';

class TranslationHttpResponse {
  const TranslationHttpResponse(
    this.statusCode,
    this.body, {
    this.headers = const {},
  });
  final int statusCode;
  final String body;
  final Map<String, String> headers;
}

abstract interface class TranslationHttpTransport {
  Future<TranslationHttpResponse> post(
    Uri uri, {
    required Map<String, String> headers,
    required String body,
  });

  Future<TranslationHttpResponse> get(
    Uri uri, {
    required Map<String, String> headers,
  });
}

class HttpTranslationTransport implements TranslationHttpTransport {
  HttpTranslationTransport([http.Client? client])
    : _client = client ?? http.Client();
  final http.Client _client;

  void close() => _client.close();

  @override
  Future<TranslationHttpResponse> post(
    Uri uri, {
    required Map<String, String> headers,
    required String body,
  }) async {
    final response = await _client.post(uri, headers: headers, body: body);
    return TranslationHttpResponse(
      response.statusCode,
      response.body,
      headers: response.headers,
    );
  }

  @override
  Future<TranslationHttpResponse> get(
    Uri uri, {
    required Map<String, String> headers,
  }) async {
    final response = await _client.get(uri, headers: headers);
    return TranslationHttpResponse(
      response.statusCode,
      response.body,
      headers: response.headers,
    );
  }
}

class DeepLUsage {
  const DeepLUsage({
    required this.characterCount,
    required this.characterLimit,
  });

  final int characterCount;
  final int characterLimit;
  int get remainingCharacters => characterLimit - characterCount;
}

class DeepLTranslationClient {
  DeepLTranslationClient({
    required this.transport,
    this.authKey,
    this.maxAttempts = 4,
    this.delay = const Duration(milliseconds: 250),
    this.endpoint = deeplFreeEndpoint,
    this.usageEndpoint = deeplUsageEndpoint,
    this.requestTimeout = const Duration(seconds: 30),
  });
  final TranslationHttpTransport transport;
  final String? authKey;
  final int maxAttempts;
  final Duration delay;
  final String endpoint;
  final String usageEndpoint;
  final Duration requestTimeout;

  Future<DeepLUsage> getUsage() async {
    final key = _requiredKey;
    var attempt = 0;
    while (true) {
      attempt++;
      try {
        final response = await transport
            .get(
              Uri.parse(usageEndpoint),
              headers: {'Authorization': 'DeepL-Auth-Key $key'},
            )
            .timeout(requestTimeout);
        if (response.statusCode == 200) {
          return _parseUsage(response.body);
        }
        if (!_retryable(response.statusCode) || attempt >= maxAttempts) {
          throw StateError(
            'DeepL usage request failed with HTTP ${response.statusCode}.',
          );
        }
        await Future<void>.delayed(_retryDelay(response, attempt));
      } on TimeoutException {
        if (attempt >= maxAttempts) {
          throw StateError('DeepL usage request timed out after retries.');
        }
        await Future<void>.delayed(delay * (1 << (attempt - 1)));
      }
    }
  }

  Future<List<String>> translate(List<String> texts) async {
    if (texts.isEmpty) return const [];
    final key = _requiredKey;
    var attempt = 0;
    while (true) {
      attempt++;
      try {
        final response = await transport
            .post(
              Uri.parse(endpoint),
              headers: {
                'Authorization': 'DeepL-Auth-Key $key',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'text': texts,
                'target_lang': 'RU',
                'source_lang': 'EN',
              }),
            )
            .timeout(requestTimeout);
        if (response.statusCode == 200) {
          return _parse(response.body, texts.length);
        }
        if (!_retryable(response.statusCode) || attempt >= maxAttempts) {
          throw StateError(
            'DeepL translation failed with HTTP ${response.statusCode}.',
          );
        }
        await Future<void>.delayed(_retryDelay(response, attempt));
      } on TimeoutException {
        if (attempt >= maxAttempts) {
          throw StateError(
            'DeepL translation request timed out after retries.',
          );
        }
        await Future<void>.delayed(delay * (1 << (attempt - 1)));
      }
    }
  }

  bool _retryable(int status) =>
      status == 429 || status >= 500 && status <= 599;

  Duration _retryDelay(TranslationHttpResponse response, int attempt) {
    final value = response.headers.entries
        .where((entry) => entry.key.toLowerCase() == 'retry-after')
        .map((entry) => entry.value)
        .firstOrNull;
    final seconds = int.tryParse(value ?? '');
    return seconds == null
        ? delay * (1 << (attempt - 1))
        : Duration(seconds: seconds);
  }

  String get _requiredKey {
    if (authKey == null || authKey!.isEmpty) {
      throw StateError('DEEPL_AUTH_KEY is required for translation.');
    }
    return authKey!;
  }

  DeepLUsage _parseUsage(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic> ||
        decoded['character_count'] is! int ||
        decoded['character_limit'] is! int) {
      throw StateError('DeepL usage response has an invalid format.');
    }
    return DeepLUsage(
      characterCount: decoded['character_count'] as int,
      characterLimit: decoded['character_limit'] as int,
    );
  }

  List<String> _parse(String body, int expected) {
    final decoded = jsonDecode(body);
    final translations = decoded is Map<String, dynamic>
        ? decoded['translations']
        : null;
    if (translations is! List || translations.length != expected) {
      throw StateError('DeepL returned an unexpected number of translations.');
    }
    return translations.map<String>((item) {
      final text = item is Map<String, dynamic> ? item['text'] : null;
      if (text is! String || text.trim().isEmpty) {
        throw StateError('DeepL returned an empty translation.');
      }
      return text;
    }).toList();
  }
}
