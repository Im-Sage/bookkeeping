import 'dart:convert';

import 'package:bookkeeping/features/settings/repositories/backup_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('full cloud JSON export includes schema_version and all 5 tables', () {
    final jsonText = BackupRepository.buildFullCloudJsonContent(
      exportedAt: DateTime.utc(2026, 12, 22, 1, 0),
      categories: const [],
      accounts: const [],
      transactions: const [],
      wealthHoldings: const [],
      assetSnapshots: const [],
    );
    final decoded = jsonDecode(jsonText) as Map<String, dynamic>;
    final tables = decoded['tables'] as Map<String, dynamic>;

    expect(decoded['schema_version'], '2.0.0');
    expect(tables.keys.toSet(), {
      'categories',
      'accounts',
      'transactions',
      'wealth_holdings',
      'asset_snapshots',
    });
  });

  test('CSV export includes UTF-8 BOM, integer-cent amount and escapes special chars', () {
    final csv = BackupRepository.buildTransactionsCsvContent([
      {
        'id': 'tx-1',
        'occurred_at': '2026-12-22T01:30:00Z',
        'type': 'expense',
        'category': {'name': '餐饮'},
        'from_account': {'name': '工资卡', 'bank_name': '招商银行'},
        'to_account': null,
        'amount_cents': 12505,
        'direction': null,
        'note': '午饭, "加蛋"\n堂食',
        'is_deleted': false,
      },
    ]);

    expect(csv.startsWith('\uFEFF'), isTrue);
    expect(csv, contains('125.05'));
    expect(csv, contains('招商银行 · 工资卡'));
    expect(csv, contains('"午饭, ""加蛋""\n堂食"'));
  });
}
