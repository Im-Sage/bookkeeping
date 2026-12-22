import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_config.dart';

/// Subscribes to Supabase Realtime `postgres_changes` for the signed-in user
/// across core bookkeeping tables and debounces burst events into callbacks.
class RealtimeSyncService {
  RealtimeSyncService({
    this._client,
    this.debounceDuration = const Duration(milliseconds: 250),
  });

  final SupabaseClient? _client;
  final Duration debounceDuration;

  RealtimeChannel? _channel;
  String? _subscribedUserId;
  final Map<String, Timer> _timers = {};

  bool get isSubscribed => _channel != null;

  void subscribe({
    required String userId,
    required VoidCallback onCategoriesChanged,
    required VoidCallback onAccountsChanged,
    required VoidCallback onTransactionsChanged,
    VoidCallback? onWealthHoldingsChanged,
    VoidCallback? onAssetSnapshotsChanged,
  }) {
    if (_subscribedUserId == userId && _channel != null) return;
    unsubscribe();

    final client = _client ?? SupabaseConfig.client;
    _subscribedUserId = userId;
    final channel = client.channel('bookkeeping_sync_$userId');

    void listenTable(String table, VoidCallback callback) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (_) => _schedule(table, callback),
      );
    }

    listenTable('categories', onCategoriesChanged);
    listenTable('accounts', onAccountsChanged);
    listenTable('transactions', onTransactionsChanged);
    if (onWealthHoldingsChanged != null) {
      listenTable('wealth_holdings', onWealthHoldingsChanged);
    }
    if (onAssetSnapshotsChanged != null) {
      listenTable('asset_snapshots', onAssetSnapshotsChanged);
    }

    channel.subscribe();
    _channel = channel;
  }

  void _schedule(String key, VoidCallback callback) {
    _timers[key]?.cancel();
    _timers[key] = Timer(debounceDuration, callback);
  }

  Future<void> unsubscribe() async {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    final channel = _channel;
    _channel = null;
    _subscribedUserId = null;
    if (channel != null) {
      final client = _client ?? SupabaseConfig.client;
      await client.removeChannel(channel);
    }
  }
}
