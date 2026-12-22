/// Pure accounting rules mirrored from `supabase/schema.sql`.
///
/// Centralizing these integer-cent calculations allows thorough unit testing
/// of total assets, liabilities, net worth, transfers, edits, and reversals.
class AccountingBalanceSnapshot {
  const AccountingBalanceSnapshot({
    required this.totalAssetsCents,
    required this.totalLiabilitiesCents,
    required this.liquidAssetsCents,
    required this.wealthAssetsCents,
  });

  final int totalAssetsCents;
  final int totalLiabilitiesCents;
  final int liquidAssetsCents;
  final int wealthAssetsCents;

  int get netWorthCents => totalAssetsCents - totalLiabilitiesCents;
}

/// Computes the balance delta for one account leg, mirroring PostgreSQL
/// `public._apply_account_effect`.
///
/// Liability accounts store a POSITIVE integer representing amount owed.
int computeAccountLegDeltaCents({
  required String accountType,
  required bool isOutflow,
  required int amountCents,
  bool reverse = false,
}) {
  assert(amountCents > 0, 'amountCents must be positive');
  var netWorthDelta = isOutflow ? -amountCents : amountCents;
  if (reverse) netWorthDelta = -netWorthDelta;
  return accountType == 'liability' ? -netWorthDelta : netWorthDelta;
}

/// Applies a transaction (`expense`, `income`, `transfer`) to an in-memory
/// map of `accountId -> (type, balanceCents)`. Returns a new map without
/// mutating inputs.
Map<String, ({String type, int balanceCents})> applyTransactionToBalances({
  required Map<String, ({String type, int balanceCents})> accounts,
  required String type,
  required int amountCents,
  String? fromAccountId,
  String? toAccountId,
  bool reverse = false,
}) {
  final next = Map<String, ({String type, int balanceCents})>.of(accounts);

  void applyLeg(String accountId, {required bool isOutflow}) {
    final current = next[accountId];
    if (current == null) {
      throw StateError('Unknown account: $accountId');
    }
    final delta = computeAccountLegDeltaCents(
      accountType: current.type,
      isOutflow: isOutflow,
      amountCents: amountCents,
      reverse: reverse,
    );
    next[accountId] = (
      type: current.type,
      balanceCents: current.balanceCents + delta,
    );
  }

  switch (type) {
    case 'expense':
      if (fromAccountId == null) {
        throw ArgumentError('expense requires fromAccountId');
      }
      applyLeg(fromAccountId, isOutflow: true);
    case 'income':
      if (toAccountId == null) {
        throw ArgumentError('income requires toAccountId');
      }
      applyLeg(toAccountId, isOutflow: false);
    case 'transfer':
      if (fromAccountId == null ||
          toAccountId == null ||
          fromAccountId == toAccountId) {
        throw ArgumentError('transfer requires two distinct accounts');
      }
      applyLeg(fromAccountId, isOutflow: true);
      applyLeg(toAccountId, isOutflow: false);
    default:
      throw ArgumentError('Unsupported transaction type: $type');
  }
  return next;
}

/// Computes aggregate asset metrics strictly from non-deleted accounts.
///
/// Mirrors `public._upsert_user_asset_snapshot` so `fixed_deposit` and
/// `wealth_product` holdings are never double-counted.
AccountingBalanceSnapshot summarizeAccounts(
  Iterable<({String type, int balanceCents, bool isLiquid, bool isDeleted})>
  accounts,
) {
  var totalAssets = 0;
  var totalLiabilities = 0;
  var liquidAssets = 0;
  var wealthAssets = 0;

  for (final account in accounts) {
    if (account.isDeleted) continue;
    if (account.type == 'liability') {
      totalLiabilities += account.balanceCents;
    } else {
      totalAssets += account.balanceCents;
      if (account.isLiquid) liquidAssets += account.balanceCents;
      if (account.type == 'fixed_deposit' ||
          account.type == 'wealth_product') {
        wealthAssets += account.balanceCents;
      }
    }
  }

  return AccountingBalanceSnapshot(
    totalAssetsCents: totalAssets,
    totalLiabilitiesCents: totalLiabilities,
    liquidAssetsCents: liquidAssets,
    wealthAssetsCents: wealthAssets,
  );
}

/// Computes valuation adjustment delta (`newValue - oldValue`).
///
/// Returns `null` when unchanged (no transaction should be inserted).
({String direction, int amountCents})? computeValuationAdjustment({
  required int oldValueCents,
  required int newValueCents,
}) {
  final delta = newValueCents - oldValueCents;
  if (delta == 0) return null;
  if (delta > 0) return (direction: 'gain', amountCents: delta);
  return (direction: 'loss', amountCents: -delta);
}
