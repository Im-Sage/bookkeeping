import 'package:flutter/foundation.dart';

import '../models/statistics_models.dart';
import '../repositories/statistics_repository.dart';

class StatisticsProvider extends ChangeNotifier {
  StatisticsProvider({StatisticsRepository? repository})
    : _repository = repository ?? StatisticsRepository();

  final StatisticsRepository _repository;
  StatisticsSnapshot? snapshot;
  Object? error;
  bool isLoading = false;

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      snapshot = await _repository.getStatistics();
    } catch (caught) {
      error = caught;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
