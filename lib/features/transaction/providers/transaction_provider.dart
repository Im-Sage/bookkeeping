import 'package:flutter/foundation.dart';

import '../models/transaction_model.dart';
import '../models/transaction_filter.dart';
import '../repositories/transaction_repository.dart';

class TransactionProvider extends ChangeNotifier {
  TransactionProvider({TransactionRepository? repository})
    : _repository = repository ?? TransactionRepository();

  final TransactionRepository _repository;
  TransactionSummary? summary;
  List<TransactionModel> recentTransactions = const [];
  List<TransactionModel> allTransactions = const [];
  Object? error;
  bool isLoading = false;
  bool isSaving = false;
  TransactionFilter filter = TransactionFilter(
    startDate: DateTime(DateTime.now().year, DateTime.now().month),
    endDate: DateTime(DateTime.now().year, DateTime.now().month + 1),
  );
  FilterSummary filterSummary = const FilterSummary(
    incomeCents: 0,
    expenseCents: 0,
  );

  Future<void> loadAll() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait<Object>([
        _repository.getSummary(),
        _repository.getRecent(),
        _repository.getAll(),
      ]);
      summary = results[0] as TransactionSummary;
      recentTransactions = results[1] as List<TransactionModel>;
      allTransactions = results[2] as List<TransactionModel>;
    } catch (caught) {
      error = caught;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> applyFilter(TransactionFilter value) async {
    filter = value;
    isLoading = true;
    notifyListeners();
    try {
      final values = await Future.wait<Object>([
        _repository.getTransactionsByFilter(filter),
        _repository.getSummaryByFilter(filter),
      ]);
      allTransactions = values[0] as List<TransactionModel>;
      filterSummary = values[1] as FilterSummary;
      error = null;
    } catch (caught) {
      error = caught;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> addTransaction(TransactionModel transaction) async {
    isSaving = true;
    error = null;
    notifyListeners();
    try {
      await _repository.add(transaction);
      await loadAll();
      return error == null;
    } catch (caught) {
      error = caught;
      notifyListeners();
      return false;
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }

  Future<bool> deleteTransaction(int id) async {
    error = null;
    try {
      await _repository.delete(id);
      await loadAll();
      await applyFilter(filter);
      return error == null;
    } catch (caught) {
      error = caught;
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateTransaction(TransactionModel transaction) async {
    isSaving = true;
    notifyListeners();
    try {
      await _repository.updateTransaction(transaction);
      await loadAll();
      await applyFilter(filter);
      return true;
    } catch (caught) {
      error = caught;
      return false;
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }
}
