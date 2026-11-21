class BackupFileAccess {
  const BackupFileAccess();

  bool get supportsFiles => false;

  Future<void> saveText({required String fileName, required String contents}) {
    throw UnsupportedError('File export is not available on this platform.');
  }

  Future<String?> pickText() async => null;
}
