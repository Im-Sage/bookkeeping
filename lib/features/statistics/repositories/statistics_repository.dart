import '../models/statistics_models.dart';

/// Legacy stub kept compilable during Phase 1 after removing `sqflite`.
///
/// Phase 4 replaces this with Supabase-backed aggregation queries.
class StatisticsRepository {
  StatisticsRepository();

  static const _notMigratedMessage =
      '本地 SQLite 已移除，统计分析将在 Phase 4 接入 Supabase 云端数据。';

  Future<StatisticsSnapshot> getStatistics({DateTime? now}) =>
      Future.error(StateError(_notMigratedMessage));
}
