import 'package:bookkeeping/features/account/models/account_model.dart';
import 'package:bookkeeping/features/dashboard/providers/dashboard_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 22);
  AccountModel acc(
    String id,
    String type,
    int balance, {
    String? bank,
    bool deleted = false,
  }) => AccountModel(
    id: id,
    name: id,
    bankName: bank,
    type: type,
    balanceCents: balance,
    isDeleted: deleted,
    createdAt: now,
    updatedAt: now,
  );

  test('groups positive non-liability accounts by category and bank', () {
    final accounts = [
      acc('a1', AccountTypes.cashChecking, 10000, bank: '招商银行'),
      acc('a2', AccountTypes.fixedDeposit, 50000, bank: '招商银行'),
      acc('a3', AccountTypes.wealthProduct, 20000),
      acc('a4', AccountTypes.liability, 8000, bank: '招商银行'),
      acc('a5', AccountTypes.cashChecking, 99999, bank: '工行', deleted: true),
    ];

    final byCategory = DashboardProvider.computeDistributionSlices(
      accounts: accounts,
      mode: 'category',
      accruedInterestCents: 500,
    );
    expect(byCategory.first.label, '定期存款 / 存单');
    expect(byCategory.first.cents, 50000);
    expect(byCategory.any((s) => s.label == '定存预估应计息' && s.cents == 500), isTrue);
    expect(byCategory.any((s) => s.label == '短期负债'), isFalse);

    final byBank = DashboardProvider.computeDistributionSlices(
      accounts: accounts,
      mode: 'bank',
    );
    expect(byBank.map((s) => s.label), ['招商银行', '未标注银行']);
    expect(byBank.first.cents, 60000);
    expect(byBank.last.cents, 20000);
  });
}
