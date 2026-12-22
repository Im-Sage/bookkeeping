import 'package:flutter/foundation.dart';

import '../models/wealth_holding_model.dart';
import '../repositories/wealth_repository.dart';

class WealthProvider extends ChangeNotifier {
  WealthProvider({WealthRepository? repository})
    : _repository = repository ?? WealthRepository();

  final WealthRepository _repository;
  List<WealthHoldingModel> holdings = const [];
  bool includeAccruedInterest = false;
  bool isLoading = false;
  bool isSaving = false;
  Object? error;

  List<WealthHoldingModel> get activeHoldings =>
      holdings.where((item) => item.isActive).toList();

  List<WealthHoldingModel> get activeDeposits =>
      activeHoldings.where((item) => item.isDeposit).toList();

  List<WealthHoldingModel> get activeWealthProducts =>
      activeHoldings.where((item) => item.isWealth).toList();

  List<WealthHoldingModel> get historyHoldings =>
      holdings.where((item) => !item.isActive && !item.isDeleted).toList();

  int get totalActivePrincipalCents =>
      activeHoldings.fold(0, (sum, item) => sum + item.principalCents);

  int get totalActiveValueCents =>
      activeHoldings.fold(0, (sum, item) => sum + item.currentValueCents);

  int totalAccruedInterestCents({DateTime? asOf}) => activeDeposits.fold(
    0,
    (sum, item) => sum + item.accruedInterestCents(asOf: asOf),
  );

  /// Active holdings with a maturity date sorted by urgency (overdue & <=7d
  /// pinned first, then <=30d, then farthest future date).
  List<WealthHoldingModel> sortedMaturityAlerts({DateTime? asOf}) {
    final items = activeHoldings
        .where((item) => item.maturityDate != null)
        .toList();
    items.sort((a, b) {
      final daysA = a.daysUntilMaturity(asOf: asOf)!;
      final daysB = b.daysUntilMaturity(asOf: asOf)!;
      return daysA.compareTo(daysB);
    });
    return items;
  }

  int urgentMaturityCount({DateTime? asOf}) => sortedMaturityAlerts(asOf: asOf)
      .where((item) {
        final level = item.maturityAlertLevel(asOf: asOf);
        return level == MaturityAlertLevel.overdue ||
            level == MaturityAlertLevel.within7Days;
      })
      .length;

  int soonMaturityCount({DateTime? asOf}) => sortedMaturityAlerts(asOf: asOf)
      .where((item) => item.maturityAlertLevel(asOf: asOf) == MaturityAlertLevel.within30Days)
      .length;

  void setIncludeAccruedInterest(bool value) {
    if (includeAccruedInterest == value) return;
    includeAccruedInterest = value;
    notifyListeners();
  }

  void reset() {
    holdings = const [];
    includeAccruedInterest = false;
    isLoading = false;
    isSaving = false;
    error = null;
    notifyListeners();
  }

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      holdings = await _repository.getHoldings();
    } catch (caught) {
      error = caught;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> upsertHolding({
    String? holdingId,
    required String accountId,
    required String productName,
    required String productType,
    required int principalCents,
    required int currentValueCents,
    int? annualRateBps,
    DateTime? startDate,
    DateTime? maturityDate,
    String status = WealthHoldingStatuses.active,
    String? fundingAccountId,
    DateTime? occurredAt,
  }) async {
    isSaving = true;
    notifyListeners();
    try {
      await _repository.upsertHolding(
        holdingId: holdingId,
        accountId: accountId,
        productName: productName,
        productType: productType,
        principalCents: principalCents,
        currentValueCents: currentValueCents,
        annualRateBps: annualRateBps,
        startDate: startDate,
        maturityDate: maturityDate,
        status: status,
        fundingAccountId: fundingAccountId,
        occurredAt: occurredAt,
      );
      await load();
      return null;
    } catch (caught) {
      return '保存失败：$caught';
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }

  Future<String?> redeemHolding({
    required String holdingId,
    required int redeemedValueCents,
    required String targetAccountId,
    DateTime? occurredAt,
    String? note,
  }) async {
    isSaving = true;
    notifyListeners();
    try {
      await _repository.redeemHolding(
        holdingId: holdingId,
        redeemedValueCents: redeemedValueCents,
        targetAccountId: targetAccountId,
        occurredAt: occurredAt,
        note: note,
      );
      await load();
      return null;
    } catch (caught) {
      return '赎回失败：$caught';
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }

  Future<({BatchCalibrationResult? result, String? error})> calibrateBatch(
    List<CalibrationDraftItem> items, {
    DateTime? occurredAt,
  }) async {
    if (items.isEmpty) {
      return (result: null, error: '没有可校准的理财持仓');
    }
    isSaving = true;
    notifyListeners();
    try {
      final result = await _repository.calibrateHoldings(
        items,
        occurredAt: occurredAt,
      );
      await load();
      return (result: result, error: null);
    } catch (caught) {
      return (result: null, error: '校准失败：$caught');
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }

  Future<String?> softDeleteHolding(String holdingId) async {
    isSaving = true;
    notifyListeners();
    try {
      await _repository.softDeleteHolding(holdingId);
      await load();
      return null;
    } catch (caught) {
      return '删除失败：$caught';
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }
}
