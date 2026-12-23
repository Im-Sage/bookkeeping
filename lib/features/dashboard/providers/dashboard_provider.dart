import 'package:flutter/foundation.dart';

import '../../account/models/account_model.dart';
import '../models/asset_snapshot_model.dart';
import '../repositories/dashboard_repository.dart';

class DashboardProvider extends ChangeNotifier {
  DashboardProvider({DashboardRepository? repository})
    : _repository = repository ?? DashboardRepository();

  final DashboardRepository _repository;
  List<AssetSnapshotModel> snapshots = const [];
  bool isLoading = false;
  bool isRecording = false;
  String distributionMode = 'category'; // 'category' | 'bank'
  bool hideAmounts = false;
  Object? error;

  void reset() {
    snapshots = const [];
    isLoading = false;
    isRecording = false;
    distributionMode = 'category';
    hideAmounts = false;
    error = null;
    notifyListeners();
  }

  void toggleHideAmounts() {
    hideAmounts = !hideAmounts;
    notifyListeners();
  }

  void setDistributionMode(String mode) {
    if (distributionMode == mode) return;
    distributionMode = mode;
    notifyListeners();
  }

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      snapshots = await _repository.getSnapshots();
    } catch (caught) {
      error = caught;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> recordTodaySnapshot() async {
    isRecording = true;
    notifyListeners();
    try {
      await _repository.recordTodaySnapshot();
      await load();
      return null;
    } catch (caught) {
      return '记录快照失败：$caught';
    } finally {
      isRecording = false;
      notifyListeners();
    }
  }

  /// Groups non-deleted, non-liability accounts by asset category or bank name.
  static List<AssetSlice> computeDistributionSlices({
    required Iterable<AccountModel> accounts,
    required String mode,
    int accruedInterestCents = 0,
  }) {
    final buckets = <String, int>{};
    for (final account in accounts) {
      if (account.isDeleted || account.isLiability) continue;
      if (account.balanceCents <= 0) continue;
      final key = mode == 'bank'
          ? ((account.bankName?.trim().isNotEmpty == true)
                ? account.bankName!.trim()
                : '未标注银行')
          : AccountTypes.label(account.type);
      buckets[key] = (buckets[key] ?? 0) + account.balanceCents;
    }
    if (accruedInterestCents > 0 && mode == 'category') {
      buckets['定存预估应计息'] =
          (buckets['定存预估应计息'] ?? 0) + accruedInterestCents;
    }
    final slices = buckets.entries
        .map((entry) => AssetSlice(label: entry.key, cents: entry.value))
        .toList()
      ..sort((a, b) => b.cents.compareTo(a.cents));
    return slices;
  }
}
