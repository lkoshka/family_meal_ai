import 'dart:convert';
import 'dart:io';

class TranslationCache {
  TranslationCache({
    required this.sourceSha256,
    Map<String, String>? names,
    Map<String, String>? categories,
  }) : names = names ?? {},
       categories = categories ?? {};
  factory TranslationCache.fromJson(Map<String, dynamic> json) =>
      TranslationCache(
        sourceSha256: json['sourceSha256'] as String,
        names: _stringMap(json['names']),
        categories: _stringMap(json['categories']),
      );
  final String sourceSha256;
  final Map<String, String> names;
  final Map<String, String> categories;

  static Map<String, String> _stringMap(dynamic value) => value is Map
      ? value.map((key, value) => MapEntry(key.toString(), value.toString()))
      : {};
  Map<String, dynamic> toJson() => {
    'sourceSha256': sourceSha256,
    'names': names,
    'categories': categories,
  };

  static Future<TranslationCache?> load(File file, String sourceSha256) async {
    if (!await file.exists()) return null;
    final cache = TranslationCache.fromJson(
      jsonDecode(await file.readAsString()) as Map<String, dynamic>,
    );
    if (cache.sourceSha256 != sourceSha256) {
      throw StateError(
        'Translation cache source SHA-256 does not match the input catalog.',
      );
    }
    return cache;
  }

  Future<void> saveAtomic(File file) async {
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(toJson())}\n',
    );
    await temporary.rename(file.path);
  }
}
