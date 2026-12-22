import 'package:flutter/foundation.dart';

import '../../../core/utils/accounting_utils.dart';
import '../models/account_model.dart';
import '../repositories/account_repository.dart';

class AccountProvider extends ChangeNotifier {
  AccountProvider({AccountRepository? repository})
    : _repository = repository ?? AccountRepository();

  final AccountRepository _repository;
  List<AccountModel> accounts = const [];
  bool isLoading = false;
  Object? error;

  AccountingBalanceSnapshot get balanceSnapshot => summarizeAccounts(
    accounts.map(
      (account) => (
        type: account.type,
        balanceCents: account.balanceCents,
        isLiquid: account.isLiquid,
        isDeleted: account.isDeleted,
      ),
    ),
  );

  int get totalAssetsCents => balanceSnapshot.totalAssetsCents;
  int get totalLiabilitiesCents => balanceSnapshot.totalLiabilitiesCents;
  int get netWorthCents => balanceSnapshot.netWorthCents;
  int get liquidAssetsCents => balanceSnapshot.liquidAssetsCents;
  int get wealthAssetsCents => balanceSnapshot.wealthAssetsCents;

  List<AccountModel> byType(String type) =>
      accounts.where((account) => account.type == type).toList();

  List<AccountModel> get checkingAccounts => byType(AccountTypes.cashChecking);
  List<AccountModel> get liabilityAccounts => byType(AccountTypes.liability);

  AccountModel? findById(String? id) {
    if (id == null) return null;
    for (final account in accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  void reset() {
    accounts = const [];
    isLoading = false;
    error = null;
    notifyListeners();
  }

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      accounts = await _repository.getActiveAccounts();
    } catch (caught) {
      error = caught;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<({AccountModel? account, String? error})> create({
    required String name,
    String? bankName,
    required String type,
    int balanceCents = 0,
    required bool isLiquid,
  }) async {
    try {
      final created = await _repository.createAccount(
        name: name,
        bankName: bankName,
        type: type,
        balanceCents: balanceCents,
        isLiquid: isLiquid,
      );
      await load();
      return (account: created, error: null);
    } catch (caught) {
      return (
        account: null,
        error: caught is StateError ? caught.message : '创建失败：$caught',
      );
    }
  }

  Future<String?> update({
    required AccountModel account,
    required String name,
    String? bankName,
    required bool isLiquid,
    int? balanceCents,
  }) async {
    try {
      await _repository.updateAccount(
        id: account.id,
        name: name,
        bankName: bankName,
        isLiquid: account.isLiability ? false : isLiquid,
        balanceCents: balanceCents,
      );
      await load();
      return null;
    } catch (caught) {
      return caught is StateError ? caught.message : '更新失败：$caught';
    }
  }

  Future<String?> delete(AccountModel account) async {
    try {
      await _repository.softDeleteAccount(account.id);
      await load();
      return null;
    } catch (caught) {
      return caught is StateError ? caught.message : '删除失败：$caught';
    }
  }
}
