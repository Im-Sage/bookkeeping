import 'package:bookkeeping/features/wealth/models/wealth_holding_model.dart';
import 'package:bookkeeping/features/wealth/providers/wealth_provider.dart';
import 'package:bookkeeping/features/wealth/repositories/wealth_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeWealthRepository extends WealthRepository {
  final List<WealthHoldingModel> items = [];
  int adjustedTransactionCount = 0;

  @override
  Future<List<WealthHoldingModel>> getHoldings() async =>
      items.where((item) => !item.isDeleted).toList();

  @override
  Future<BatchCalibrationResult> calibrateHoldings(
    List<CalibrationDraftItem> drafts, {
    DateTime? occurredAt,
  }) async {
    final now = occurredAt ?? DateTime(2026, 12, 22, 10, 0);
    var adjusted = 0;
    for (final draft in drafts) {
      final index = items.indexWhere((i) => i.id == draft.holdingId);
      final old = items[index];
      final delta = draft.newValueCents - old.currentValueCents;
      if (delta != 0) adjusted++;
      items[index] = WealthHoldingModel(
        id: old.id,
        accountId: old.accountId,
        productName: old.productName,
        productType: old.productType,
        principalCents: old.principalCents,
        currentValueCents: draft.newValueCents,
        annualRateBps: old.annualRateBps,
        startDate: old.startDate,
        maturityDate: old.maturityDate,
        status: old.status,
        lastCalibratedAt: now,
        createdAt: old.createdAt,
        updatedAt: now,
      );
    }
    adjustedTransactionCount += adjusted;
    return BatchCalibrationResult(
      calibratedCount: drafts.length,
      adjustedCount: adjusted,
    );
  }
}

void main() {
  final now = DateTime(2026, 12, 22);

  WealthHoldingModel buildHolding({
    required String id,
    required String type,
    required int principalCents,
    required int currentValueCents,
    String status = WealthHoldingStatuses.active,
    int? annualRateBps,
    DateTime? startDate,
    DateTime? maturityDate,
  }) => WealthHoldingModel(
    id: id,
    accountId: 'acc-$id',
    productName: '产品 $id',
    productType: type,
    principalCents: principalCents,
    currentValueCents: currentValueCents,
    annualRateBps: annualRateBps,
    startDate: startDate,
    maturityDate: maturityDate,
    status: status,
    createdAt: now,
    updatedAt: now,
  );

  test('deposit accrued interest and term progress are accurate', () {
    final deposit = buildHolding(
      id: 'd1',
      type: WealthProductTypes.fixedDeposit,
      principalCents: 10000000, // ¥100,000.00
      currentValueCents: 10000000,
      annualRateBps: 215, // 2.15%
      startDate: DateTime(2026, 1, 1),
      maturityDate: DateTime(2027, 1, 1),
    );

    expect(deposit.accruedInterestCents(asOf: DateTime(2026, 1, 1)), 0);
    expect(deposit.accruedInterestCents(asOf: DateTime(2027, 1, 1)), 215000);
    expect(deposit.termProgress(asOf: DateTime(2026, 7, 2)), closeTo(0.4986, 0.01));
    expect(deposit.expectedMaturityInterestCents(), 215000);
  });

  test('maturity alerts classify overdue, 7d, 30d and sort by urgency', () {
    final repo = _FakeWealthRepository()
      ..items.addAll([
        buildHolding(
          id: 'normal',
          type: WealthProductTypes.fixedDeposit,
          principalCents: 10000,
          currentValueCents: 10000,
          maturityDate: DateTime(2027, 3, 1),
        ),
        buildHolding(
          id: 'soon30',
          type: WealthProductTypes.cd,
          principalCents: 10000,
          currentValueCents: 10000,
          maturityDate: DateTime(2027, 1, 10),
        ),
        buildHolding(
          id: 'urgent7',
          type: WealthProductTypes.fixedDeposit,
          principalCents: 10000,
          currentValueCents: 10000,
          maturityDate: DateTime(2026, 12, 26),
        ),
        buildHolding(
          id: 'overdue',
          type: WealthProductTypes.fixedDeposit,
          principalCents: 10000,
          currentValueCents: 10000,
          maturityDate: DateTime(2026, 12, 20),
        ),
      ]);
    final provider = WealthProvider(repository: repo)..holdings = repo.items;

    final sorted = provider.sortedMaturityAlerts(asOf: now);
    expect(sorted.map((e) => e.id), ['overdue', 'urgent7', 'soon30', 'normal']);
    expect(sorted[0].maturityAlertLevel(asOf: now), MaturityAlertLevel.overdue);
    expect(sorted[1].maturityAlertLevel(asOf: now), MaturityAlertLevel.within7Days);
    expect(sorted[2].maturityAlertLevel(asOf: now), MaturityAlertLevel.within30Days);
    expect(sorted[3].maturityAlertLevel(asOf: now), MaturityAlertLevel.normal);
    expect(provider.urgentMaturityCount(asOf: now), 2);
    expect(provider.soonMaturityCount(asOf: now), 1);
  });

  test('batch calibration handles positive, negative and zero deltas', () async {
    final repo = _FakeWealthRepository()
      ..items.addAll([
        buildHolding(
          id: 'gain',
          type: WealthProductTypes.navWealth,
          principalCents: 100000,
          currentValueCents: 100000,
        ),
        buildHolding(
          id: 'loss',
          type: WealthProductTypes.navWealth,
          principalCents: 100000,
          currentValueCents: 100000,
        ),
        buildHolding(
          id: 'same',
          type: WealthProductTypes.liquidWealth,
          principalCents: 50000,
          currentValueCents: 50000,
        ),
      ]);
    final provider = WealthProvider(repository: repo)..holdings = repo.items;

    final outcome = await provider.calibrateBatch([
      const CalibrationDraftItem(holdingId: 'gain', newValueCents: 101250),
      const CalibrationDraftItem(holdingId: 'loss', newValueCents: 99200),
      const CalibrationDraftItem(holdingId: 'same', newValueCents: 50000),
    ]);

    expect(outcome.error, isNull);
    expect(outcome.result?.calibratedCount, 3);
    expect(outcome.result?.adjustedCount, 2); // zero delta skips tx
    expect(repo.adjustedTransactionCount, 2);
    expect(provider.holdings.firstWhere((e) => e.id == 'gain').currentValueCents, 101250);
    expect(provider.holdings.firstWhere((e) => e.id == 'loss').currentValueCents, 99200);
    expect(provider.holdings.firstWhere((e) => e.id == 'same').lastCalibratedAt, isNotNull);
  });

  test('matured unredeemed holdings stay in active totals, interest and alerts', () {
    final repo = _FakeWealthRepository()
      ..items.addAll([
        buildHolding(
          id: 'matured_deposit',
          type: WealthProductTypes.fixedDeposit,
          principalCents: 10000000, // ¥100,000.00
          currentValueCents: 10000000,
          status: WealthHoldingStatuses.matured,
          annualRateBps: 215, // 2.15%
          startDate: DateTime(2025, 12, 1),
          maturityDate: DateTime(2026, 12, 1),
        ),
        buildHolding(
          id: 'matured_wealth',
          type: WealthProductTypes.navWealth,
          principalCents: 50000,
          currentValueCents: 52000,
          status: WealthHoldingStatuses.matured,
        ),
        buildHolding(
          id: 'redeemed_wealth',
          type: WealthProductTypes.navWealth,
          principalCents: 30000,
          currentValueCents: 31000,
          status: WealthHoldingStatuses.redeemed,
        ),
      ]);
    final provider = WealthProvider(repository: repo)..holdings = repo.items;

    expect(provider.activeHoldings.map((e) => e.id), [
      'matured_deposit',
      'matured_wealth',
    ]);
    expect(provider.activeDeposits.map((e) => e.id), ['matured_deposit']);
    expect(provider.activeWealthProducts.map((e) => e.id), ['matured_wealth']);
    expect(provider.historyHoldings.map((e) => e.id), ['redeemed_wealth']);
    expect(provider.totalActivePrincipalCents, 10050000);
    expect(provider.totalActiveValueCents, 10052000);
    // Interest capped at maturity date (365 days -> ¥2,150.00 = 215000 cents)
    expect(provider.totalAccruedInterestCents(asOf: now), 215000);
    expect(provider.urgentMaturityCount(asOf: now), 1);
  });
}
