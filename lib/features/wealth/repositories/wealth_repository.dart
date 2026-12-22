import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_config.dart';
import '../../../core/utils/money_utils.dart';
import '../models/wealth_holding_model.dart';

class WealthRepository {
  WealthRepository({this._client});

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? SupabaseConfig.client;

  static const _selectColumns =
      'id, account_id, product_name, product_type, principal_cents, '
      'current_value_cents, annual_rate_bps, start_date, maturity_date, '
      'status, last_calibrated_at, created_at, updated_at, is_deleted, '
      'account:accounts!account_id(name, bank_name)';

  Future<List<WealthHoldingModel>> getHoldings() async {
    final rows = await _db
        .from('wealth_holdings')
        .select(_selectColumns)
        .eq('is_deleted', false)
        .order('status', ascending: true)
        .order('maturity_date', ascending: true)
        .order('created_at', ascending: false);
    return rows
        .map((row) => WealthHoldingModel.fromMap(Map<String, Object?>.from(row)))
        .toList();
  }

  Future<WealthHoldingModel> upsertHolding({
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
    final raw = await _db.rpc(
      'upsert_wealth_holding',
      params: {
        'p_holding_id': holdingId,
        'p_account_id': accountId,
        'p_product_name': productName.trim(),
        'p_product_type': productType,
        'p_principal_cents': principalCents,
        'p_current_value_cents': currentValueCents,
        'p_annual_rate_bps': annualRateBps,
        'p_start_date': startDate == null ? null : formatDate(startDate),
        'p_maturity_date': maturityDate == null
            ? null
            : formatDate(maturityDate),
        'p_status': status,
        'p_funding_account_id': fundingAccountId,
        'p_occurred_at': (occurredAt ?? DateTime.now())
            .toUtc()
            .toIso8601String(),
      },
    );
    return WealthHoldingModel.fromMap(Map<String, Object?>.from(raw as Map));
  }

  Future<WealthHoldingModel> redeemHolding({
    required String holdingId,
    required int redeemedValueCents,
    required String targetAccountId,
    DateTime? occurredAt,
    String? note,
  }) async {
    final raw = await _db.rpc(
      'redeem_wealth_holding',
      params: {
        'p_holding_id': holdingId,
        'p_redeemed_value_cents': redeemedValueCents,
        'p_target_account_id': targetAccountId,
        'p_occurred_at': (occurredAt ?? DateTime.now())
            .toUtc()
            .toIso8601String(),
        'p_note': note,
      },
    );
    return WealthHoldingModel.fromMap(Map<String, Object?>.from(raw as Map));
  }

  Future<BatchCalibrationResult> calibrateHoldings(
    List<CalibrationDraftItem> items, {
    DateTime? occurredAt,
  }) async {
    final raw = await _db.rpc(
      'calibrate_wealth_holdings',
      params: {
        'p_items': items.map((item) => item.toJson()).toList(),
        'p_occurred_at': (occurredAt ?? DateTime.now())
            .toUtc()
            .toIso8601String(),
      },
    );
    return BatchCalibrationResult.fromMap(
      Map<String, Object?>.from(raw as Map),
    );
  }

  Future<void> softDeleteHolding(String holdingId) async {
    await _db.rpc(
      'soft_delete_wealth_holding',
      params: {'p_holding_id': holdingId},
    );
  }
}
