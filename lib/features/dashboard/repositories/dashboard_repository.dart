import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_config.dart';
import '../models/asset_snapshot_model.dart';

class DashboardRepository {
  DashboardRepository({this._client});

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? SupabaseConfig.client;

  Future<List<AssetSnapshotModel>> getSnapshots({int limit = 90}) async {
    final rows = await _db
        .from('asset_snapshots')
        .select()
        .order('snapshot_date', ascending: false)
        .limit(limit);
    return rows
        .map((row) => AssetSnapshotModel.fromMap(Map<String, Object?>.from(row)))
        .toList()
        .reversed
        .toList();
  }

  Future<AssetSnapshotModel> recordTodaySnapshot() async {
    final raw = await _db.rpc('record_daily_asset_snapshot');
    return AssetSnapshotModel.fromMap(Map<String, Object?>.from(raw as Map));
  }
}
