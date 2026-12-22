import 'dart:convert';

import 'package:bookkeeping/features/settings/repositories/backup_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final repository = BackupRepository();

  String buildSampleJson({required String exportedAt, String txType = 'expense'}) {
    return jsonEncode({
      'app_version': '1.0.0',
      'exported_at': exportedAt,
      'categories': [
        {
          'id': 1,
          'name': '餐饮',
          'type': 'expense',
          'icon': null,
          'sort_order': 0,
          'is_deleted': 0,
          'created_at': '2026-07-11T10:00:00.000',
        },
        {
          'id': 2,
          'name': '旧分类',
          'type': 'expense',
          'icon': null,
          'sort_order': 1,
          'is_deleted': 1,
          'created_at': '2026-07-11T10:00:00.000',
        },
      ],
      'transactions': [
        {
          'id': 10,
          'type': txType,
          'category_id': 1,
          'amount_cents': 1250,
          'note': '午饭',
          'occurred_at': '2026-07-11T12:00:00.000',
          'created_at': '2026-07-11T12:01:00.000',
          'updated_at': '2026-07-11T12:01:00.000',
          'is_deleted': 0,
        },
        {
          'id': 11,
          'type': 'expense',
          'category_id': 2,
          'amount_cents': 500,
          'note': null,
          'occurred_at': '2026-07-10T09:00:00.000',
          'created_at': '2026-07-10T09:01:00.000',
          'updated_at': '2026-07-10T09:05:00.000',
          'is_deleted': 1,
        },
      ],
    });
  }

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

  test('rejects transaction/category type mismatch', () {
    expect(
      () => repository.validateLegacyBackup(
        buildSampleJson(exportedAt: '2026-07-11T15:00:00.000', txType: 'income'),
      ),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('builds idempotent migration payload independent of exported_at', () {
    final first = repository.validateLegacyBackup(
      buildSampleJson(exportedAt: '2026-07-11T15:00:00.000'),
    );
    final second = repository.validateLegacyBackup(
      buildSampleJson(exportedAt: '2026-12-22T09:30:00.000'),
    );

    expect(first.activeTransactionCount, 1);
    expect(first.deletedTransactionCount, 1);

    final payloadA = BackupRepository.buildLegacyMigrationPayload(
      backup: first,
      userId: 'user-uuid-123',
    );
    final payloadB = BackupRepository.buildLegacyMigrationPayload(
      backup: second,
      userId: 'user-uuid-123',
    );

    expect(payloadA.transactions.first['id'], payloadB.transactions.first['id']);
    expect(payloadA.categories.first['is_deleted'], isFalse);
    expect(payloadA.categories.last['is_deleted'], isTrue);
    expect((payloadA.transactions.first['occurred_at'] as String).endsWith('Z'), isTrue);
  });
}
