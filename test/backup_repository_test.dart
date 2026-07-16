import 'dart:convert';

import 'package:bookkeeping/features/settings/repositories/backup_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final repository = BackupRepository();

  test('rejects malformed JSON before changing the database', () async {
    expect(
      () => repository.importBackupBytes(utf8.encode('{invalid')),
      throwsA(
        isA<BackupFormatException>().having(
          (error) => error.message,
          'message',
          '文件不是有效的 JSON',
        ),
      ),
    );
  });

  test('rejects a backup with missing required fields', () async {
    expect(
      () => repository.importBackupBytes(utf8.encode('{}')),
      throwsA(isA<BackupFormatException>()),
    );
  });
}
