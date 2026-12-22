import 'package:bookkeeping/features/account/models/account_model.dart';
import 'package:bookkeeping/features/account/providers/account_provider.dart';
import 'package:bookkeeping/features/account/repositories/account_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAccountRepository extends AccountRepository {
  final List<AccountModel> items = [];

  @override
  Future<List<AccountModel>> getActiveAccounts() async =>
      items.where((item) => !item.isDeleted).toList();

  @override
  Future<AccountModel> createAccount({
    required String name,
    String? bankName,
    required String type,
    int balanceCents = 0,
    required bool isLiquid,
    String currency = 'CNY',
  }) async {
    final now = DateTime(2026, 7, 11);
    final created = AccountModel(
      id: 'acc-${items.length + 1}',
      name: name,
      bankName: bankName,
      type: type,
      balanceCents: balanceCents,
      isLiquid: type == AccountTypes.liability ? false : isLiquid,
      currency: currency,
      createdAt: now,
      updatedAt: now,
    );
    items.add(created);
    return created;
  }
}

void main() {
  test('computes total assets, liabilities, net worth and liquidity accurately', () async {
    final provider = AccountProvider(repository: _FakeAccountRepository());

    await provider.create(
      name: '工资卡',
      type: AccountTypes.cashChecking,
      balanceCents: 100000,
      isLiquid: true,
    );
    await provider.create(
      name: '三年定存',
      type: AccountTypes.fixedDeposit,
      balanceCents: 500000,
      isLiquid: false,
    );
    await provider.create(
      name: '招行信用卡',
      type: AccountTypes.liability,
      balanceCents: 30000,
      isLiquid: false,
    );

    expect(provider.totalAssetsCents, 600000);
    expect(provider.totalLiabilitiesCents, 30000);
    expect(provider.netWorthCents, 570000);
    expect(provider.liquidAssetsCents, 100000);
    expect(provider.wealthAssetsCents, 500000);
  });
}
