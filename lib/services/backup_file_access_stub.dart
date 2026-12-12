import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class BackupFileAccess {
  const BackupFileAccess();

  bool get supportsFiles => true;

  Future<bool> saveText({
    required String fileName,
    required String contents,
  }) async {
    final saved = await FilePicker.saveFile(
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(contents)),
      mimeType: 'application/json',
    );
    return saved != null;
  }

  Future<String?> pickText() async {
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null) return null;
    return utf8.decode(await file.readAsBytes());
  }
}
