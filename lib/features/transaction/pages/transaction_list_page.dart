import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../category/models/category_model.dart';
import '../../category/repositories/category_repository.dart';
import '../models/transaction_filter.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../transaction_formatters.dart';
import 'add_transaction_page.dart';

class TransactionListPage extends StatefulWidget {
  const TransactionListPage({super.key});
  @override
  State<TransactionListPage> createState() => _TransactionListPageState();
}

class _TransactionListPageState extends State<TransactionListPage> {
  final _keyword = TextEditingController();
  List<CategoryModel> _categories = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _categories = await CategoryRepository().getAllActiveCategories();
      if (mounted) {
        setState(() {});
        await context.read<TransactionProvider>().applyFilter(
          context.read<TransactionProvider>().filter,
        );
      }
    });
  }

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _setPeriod(String value) async {
    final now = DateTime.now();
    DateTime? start;
    DateTime? end;
    if (value == 'month') {
      start = DateTime(now.year, now.month);
      end = DateTime(now.year, now.month + 1);
    }
    if (value == 'last') {
      start = DateTime(now.year, now.month - 1);
      end = DateTime(now.year, now.month);
    }
    if (value == 'three') {
      start = DateTime(now.year, now.month - 2);
      end = DateTime(now.year, now.month + 1);
    }
    final current = context.read<TransactionProvider>().filter;
    await context.read<TransactionProvider>().applyFilter(
      TransactionFilter(
        startDate: start,
        endDate: end,
        type: current.type,
        categoryId: current.categoryId,
        keyword: current.keyword,
      ),
    );
  }

  Future<void> _confirmDelete(TransactionModel item) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('是否删除这条记录？'),
        content: const Text('删除后该记录将不再计入明细和统计。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      await context.read<TransactionProvider>().deleteTransaction(item.id!);
    }
  }

  Future<void> _edit(TransactionModel item) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddTransactionPage(transaction: item)),
    );
    if (changed == true && mounted) {
      await context.read<TransactionProvider>().applyFilter(
        context.read<TransactionProvider>().filter,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TransactionProvider>();
    final filter = provider.filter;
    return Scaffold(
      appBar: AppBar(title: const Text('收支明细')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final entry in const {
                  'month': '本月',
                  'last': '上月',
                  'three': '近3月',
                  'all': '全部',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(entry.value),
                      onPressed: () => _setPeriod(entry.key),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    avatar: const Icon(Icons.filter_alt_off, size: 18),
                    label: const Text('清空筛选'),
                    onPressed: () {
                      _keyword.clear();
                      provider.applyFilter(const TransactionFilter());
                    },
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        initialValue: filter.type,
                        decoration: const InputDecoration(
                          labelText: '类型',
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: null, child: Text('全部')),
                          DropdownMenuItem(value: 'expense', child: Text('支出')),
                          DropdownMenuItem(value: 'income', child: Text('收入')),
                        ],
                        onChanged: (value) => provider.applyFilter(
                          filter.copyWith(
                            type: value,
                            clearType: value == null,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<int?>(
                        initialValue: filter.categoryId,
                        decoration: const InputDecoration(
                          labelText: '分类',
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('全部'),
                          ),
                          ..._categories.map(
                            (item) => DropdownMenuItem(
                              value: item.id,
                              child: Text(item.name),
                            ),
                          ),
                        ],
                        onChanged: (value) => provider.applyFilter(
                          filter.copyWith(
                            categoryId: value,
                            clearCategory: value == null,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _keyword,
                  decoration: InputDecoration(
                    labelText: '搜索备注',
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.search),
                      onPressed: () => provider.applyFilter(
                        filter.copyWith(
                          keyword: _keyword.text,
                          clearKeyword: _keyword.text.trim().isEmpty,
                        ),
                      ),
                    ),
                  ),
                  onSubmitted: (value) => provider.applyFilter(
                    filter.copyWith(
                      keyword: value,
                      clearKeyword: value.trim().isEmpty,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _SummaryBar(summary: provider.filterSummary),
          Expanded(
            child: provider.isLoading
                ? const Center(child: CircularProgressIndicator())
                : provider.allTransactions.isEmpty
                ? const Center(child: Text('暂无搜索结果'))
                : RefreshIndicator(
                    onRefresh: () => provider.applyFilter(provider.filter),
                    child: ListView.separated(
                      itemCount: provider.allTransactions.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = provider.allTransactions[index];
                        final signed = item.isExpense
                            ? -item.amountCents
                            : item.amountCents;
                        return ListTile(
                          onTap: () => _edit(item),
                          title: Row(
                            children: [
                              Expanded(child: Text(item.categoryName ?? '未分类')),
                              Text(
                                formatAmount(signed, signed: true),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: item.isExpense
                                      ? Colors.red
                                      : Colors.green,
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            [
                              if (item.note?.isNotEmpty == true) item.note!,
                              formatDateTime(item.occurredAt),
                            ].join(' · '),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: '删除',
                            onPressed: () => _confirmDelete(item),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.summary});
  final FilterSummary summary;
  @override
  Widget build(BuildContext context) => Container(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        Text(
          '收入 ${formatAmount(summary.incomeCents)}',
          style: const TextStyle(color: Colors.green),
        ),
        Text(
          '支出 ${formatAmount(summary.expenseCents)}',
          style: const TextStyle(color: Colors.red),
        ),
        Text('结余 ${formatAmount(summary.balanceCents)}'),
      ],
    ),
  );
}
