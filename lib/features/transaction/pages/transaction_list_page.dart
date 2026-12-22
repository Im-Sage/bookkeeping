import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/money_utils.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../account/providers/account_provider.dart';
import '../../category/providers/category_provider.dart';
import '../models/transaction_filter.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import 'add_transaction_page.dart';

class TransactionListPage extends StatefulWidget {
  const TransactionListPage({super.key});

  @override
  State<TransactionListPage> createState() => _TransactionListPageState();
}

class _TransactionListPageState extends State<TransactionListPage> {
  final _keyword = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final txProvider = context.read<TransactionProvider>();
      _keyword.text = txProvider.filter.keyword ?? '';
      txProvider.applyFilter(txProvider.filter);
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
    } else if (value == 'last') {
      start = DateTime(now.year, now.month - 1);
      end = DateTime(now.year, now.month);
    } else if (value == 'three') {
      start = DateTime(now.year, now.month - 2);
      end = DateTime(now.year, now.month + 1);
    }
    final current = context.read<TransactionProvider>().filter;
    await context.read<TransactionProvider>().applyFilter(
      current.copyWith(
        startDate: start,
        endDate: end,
        clearStartDate: start == null,
        clearEndDate: end == null,
      ),
    );
  }

  Future<void> _pickCustomDateRange() async {
    final current = context.read<TransactionProvider>().filter;
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 2),
      initialDateRange: current.startDate != null && current.endDate != null
          ? DateTimeRange(
              start: current.startDate!,
              end: current.endDate!.subtract(const Duration(days: 1)),
            )
          : null,
    );
    if (picked == null || !mounted) return;
    await context.read<TransactionProvider>().applyFilter(
      current.copyWith(
        startDate: DateTime(
          picked.start.year,
          picked.start.month,
          picked.start.day,
        ),
        endDate: DateTime(
          picked.end.year,
          picked.end.month,
          picked.end.day + 1,
        ),
      ),
    );
  }

  Future<void> _confirmDelete(TransactionModel item) async {
    if (item.isValuationAdjust) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('估值校准流水请通过理财校准页重新校准，不支持直接删除。')),
      );
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('是否删除这条记录？'),
        content: const Text('删除后将通过云端事务自动回滚关联账户余额，且不再计入明细和统计。'),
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
    if (yes != true || !mounted) return;
    final ok = await context.read<TransactionProvider>().deleteTransaction(
      item.id!,
    );
    if (ok && mounted) {
      await context.read<AccountProvider>().load();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '删除失败：${context.read<TransactionProvider>().error ?? '请重试'}',
          ),
        ),
      );
    }
  }

  Future<void> _edit(TransactionModel item) async {
    if (item.isValuationAdjust) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('估值校准流水由理财批量校准生成，请重新校准持仓市值。')),
      );
      return;
    }
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddTransactionPage(transaction: item)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TransactionProvider>();
    final categories = context.watch<CategoryProvider>().allActive;
    final accounts = context.watch<AccountProvider>().accounts;
    final filter = provider.filter;

    return Scaffold(
      appBar: AppBar(
        title: const Text('收支与账务明细'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: () async {
              final accountProvider = context.read<AccountProvider>();
              final categoryProvider = context.read<CategoryProvider>();
              await Future.wait([
                provider.loadAll(),
                accountProvider.load(),
                categoryProvider.load(),
              ]);
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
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
                    avatar: const Icon(Icons.date_range, size: 18),
                    label: Text(
                      filter.startDate != null && filter.endDate != null
                          ? '${formatDate(filter.startDate!)} ~ ${formatDate(filter.endDate!.subtract(const Duration(days: 1)))}'
                          : '自定义日期',
                    ),
                    onPressed: _pickCustomDateRange,
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.filter_alt_off, size: 18),
                  label: const Text('清空筛选'),
                  onPressed: () {
                    _keyword.clear();
                    provider.applyFilter(const TransactionFilter());
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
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
                          DropdownMenuItem(
                            value: TransactionTypes.expense,
                            child: Text('支出'),
                          ),
                          DropdownMenuItem(
                            value: TransactionTypes.income,
                            child: Text('收入'),
                          ),
                          DropdownMenuItem(
                            value: TransactionTypes.transfer,
                            child: Text('转账'),
                          ),
                          DropdownMenuItem(
                            value: TransactionTypes.valuationAdjust,
                            child: Text('估值校准'),
                          ),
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
                      child: DropdownButtonFormField<String?>(
                        initialValue:
                            categories.any((c) => c.id == filter.categoryId)
                            ? filter.categoryId
                            : null,
                        decoration: const InputDecoration(
                          labelText: '分类',
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('全部'),
                          ),
                          ...categories.map(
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
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        initialValue:
                            accounts.any((a) => a.id == filter.accountId)
                            ? filter.accountId
                            : null,
                        decoration: const InputDecoration(
                          labelText: '账户',
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('全部账户'),
                          ),
                          ...accounts.map(
                            (account) => DropdownMenuItem(
                              value: account.id,
                              child: Text(
                                account.displayName,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (value) => provider.applyFilter(
                          filter.copyWith(
                            accountId: value,
                            clearAccount: value == null,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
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
                    ),
                  ],
                ),
              ],
            ),
          ),
          _SummaryBar(summary: provider.filterSummary),
          Expanded(
            child: provider.isLoading && provider.allTransactions.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : provider.allTransactions.isEmpty
                ? const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: '暂无记录',
                    subtitle: '当前筛选条件下没有匹配的流水。',
                  )
                : RefreshIndicator(
                    onRefresh: () => provider.applyFilter(provider.filter),
                    child: ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: provider.allTransactions.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = provider.allTransactions[index];
                        return TransactionListTile(
                          transaction: item,
                          onTap: () => _edit(item),
                          onDelete: item.isValuationAdjust
                              ? null
                              : () => _confirmDelete(item),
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

class TransactionListTile extends StatelessWidget {
  const TransactionListTile({
    super.key,
    required this.transaction,
    this.onTap,
    this.onDelete,
  });

  final TransactionModel transaction;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Color amountColor;
    final IconData icon;
    final String title;
    final String amountText;
    final String accountText;

    if (transaction.isExpense) {
      amountColor = Colors.red;
      icon = Icons.arrow_upward;
      title = transaction.categoryName ?? '未分类支出';
      amountText = formatAmount(-transaction.amountCents, signed: true);
      accountText = transaction.fromAccountName ?? '';
    } else if (transaction.isIncome) {
      amountColor = Colors.green;
      icon = Icons.arrow_downward;
      title = transaction.categoryName ?? '未分类收入';
      amountText = formatAmount(transaction.amountCents, signed: true);
      accountText = transaction.toAccountName ?? '';
    } else if (transaction.isTransfer) {
      amountColor = theme.colorScheme.primary;
      icon = Icons.swap_horiz;
      title = '内部转账';
      amountText = formatAmount(transaction.amountCents);
      accountText =
          '${transaction.fromAccountName ?? '账户'} → ${transaction.toAccountName ?? '账户'}';
    } else {
      final isGain = transaction.direction == 'gain';
      amountColor = isGain ? Colors.green : Colors.orange;
      icon = Icons.tune;
      title = isGain ? '估值盈余校准' : '估值亏损校准';
      amountText = formatAmount(
        isGain ? transaction.amountCents : -transaction.amountCents,
        signed: true,
      );
      accountText = isGain
          ? (transaction.toAccountName ?? '')
          : (transaction.fromAccountName ?? '');
    }

    final subtitleParts = [
      if (accountText.isNotEmpty) accountText,
      if (transaction.note?.isNotEmpty == true) transaction.note!,
      formatDateTime(transaction.occurredAt),
    ];

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: amountColor.withValues(alpha: 0.14),
        foregroundColor: amountColor,
        child: Icon(icon, size: 20),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 8),
          Text(
            amountText,
            style: TextStyle(fontWeight: FontWeight.w700, color: amountColor),
          ),
        ],
      ),
      subtitle: Text(
        subtitleParts.join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: onDelete == null
          ? null
          : PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') onTap?.call();
                if (value == 'delete') onDelete?.call();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('编辑')),
                PopupMenuItem(value: 'delete', child: Text('删除')),
              ],
            ),
    );
  }
}

class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.summary});

  final FilterSummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Text(
                '日常收入 ${formatAmount(summary.incomeCents)}',
                style: const TextStyle(color: Colors.green),
              ),
              Text(
                '日常支出 ${formatAmount(summary.expenseCents)}',
                style: const TextStyle(color: Colors.red),
              ),
              Text('结余 ${formatAmount(summary.balanceCents)}'),
            ],
          ),
        ],
      ),
    );
  }
}
