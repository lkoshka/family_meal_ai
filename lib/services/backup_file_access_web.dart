// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;

class BackupFileAccess {
  const BackupFileAccess();

  bool get supportsFiles => true;

  Future<bool> saveText({
    required String fileName,
    required String contents,
  }) async {
    final blob = html.Blob(<Object>[
      utf8.encode(contents),
    ], 'application/json;charset=utf-8');
    final url = html.Url.createObjectUrlFromBlob(blob);
    try {
      html.AnchorElement(href: url)
        ..download = fileName
        ..style.display = 'none'
        ..click();
    } finally {
      Timer(const Duration(seconds: 1), () => html.Url.revokeObjectUrl(url));
    }
    return true;
  }

  Future<String?> pickText() {
    final completer = Completer<String?>();
    final input = html.FileUploadInputElement()
      ..accept = '.familymeal,.json,application/json';

    late StreamSubscription<html.Event> focusSubscription;
    var changeStarted = false;

    void finish(String? value) {
      if (completer.isCompleted) return;
      focusSubscription.cancel();
      completer.complete(value);
    }

    focusSubscription = html.window.onFocus.listen((_) {
      Timer(const Duration(milliseconds: 400), () {
        if (!changeStarted) finish(null);
      });
    });

    input.onChange.first.then((_) {
      changeStarted = true;
      final files = input.files;
      if (files == null || files.isEmpty) {
        finish(null);
        return;
      }
      final reader = html.FileReader();
      reader.onError.first.then((_) => finish(null));
      reader.onLoad.first.then((_) => finish(reader.result as String?));
      reader.readAsText(files.first, 'utf-8');
    });

    input.click();
    return completer.future;
  }
}
