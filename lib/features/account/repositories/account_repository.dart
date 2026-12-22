import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_config.dart';
import '../models/account_model.dart';

class AccountRepository {
  AccountRepository({this._client});

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? SupabaseConfig.client;

  Future<List<AccountModel>> getActiveAccounts() async {
    final rows = await _db
        .from('accounts')
        .select()
        .eq('is_deleted', false)
        .order('type', ascending: true)
        .order('sort_order', ascending: true)
        .order('created_at', ascending: true);
    return rows
        .map((row) => AccountModel.fromMap(Map<String, Object?>.from(row)))
        .toList();
  }

  Future<AccountModel> createAccount({
    required String name,
    String? bankName,
    required String type,
    int balanceCents = 0,
    required bool isLiquid,
    String currency = 'CNY',
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) throw StateError('账户名称不能为空');
    final trimmedBank = bankName?.trim();

    final maxRows = await _db
        .from('accounts')
        .select('sort_order')
        .eq('type', type)
        .eq('is_deleted', false)
        .order('sort_order', ascending: false)
        .limit(1);
    final nextOrder = maxRows.isEmpty
        ? 0
        : ((maxRows.first['sort_order'] as num?)?.toInt() ?? -1) + 1;

    final row = await _db
        .from('accounts')
        .insert({
          'name': trimmedName,
          'bank_name': (trimmedBank == null || trimmedBank.isEmpty)
              ? null
              : trimmedBank,
          'type': type,
          'balance_cents': balanceCents,
          'is_liquid': type == AccountTypes.liability ? false : isLiquid,
          'currency': currency,
          'sort_order': nextOrder,
          'is_deleted': false,
        })
        .select()
        .single();
    return AccountModel.fromMap(Map<String, Object?>.from(row));
  }

  Future<void> updateAccount({
    required String id,
    required String name,
    String? bankName,
    required bool isLiquid,
    int? balanceCents,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) throw StateError('账户名称不能为空');
    final trimmedBank = bankName?.trim();

    final payload = <String, Object?>{
      'name': trimmedName,
      'bank_name': (trimmedBank == null || trimmedBank.isEmpty)
          ? null
          : trimmedBank,
      'is_liquid': isLiquid,
      'balance_cents': ?balanceCents,
    };
    await _db.from('accounts').update(payload).eq('id', id);
  }

  Future<void> softDeleteAccount(String id) async {
    await _db.from('accounts').update({'is_deleted': true}).eq('id', id);
  }
}
