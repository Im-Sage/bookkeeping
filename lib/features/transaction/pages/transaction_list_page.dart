import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/money_utils.dart';
import '../../../shared/themes/app_theme.dart';
import '../../../shared/utils/category_icons.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/page_container.dart';
import '../../account/providers/account_provider.dart';
import '../../category/providers/category_provider.dart';
import '../models/transaction_filter.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import 'add_transaction_page.dart';

class DailyTransactionGroup {
  const DailyTransactionGroup({
    required this.date,
    required this.items,
    required this.incomeCents,
    required this.expenseCents,
  });

  final DateTime date;
  final List<TransactionModel> items;
  final int incomeCents;
  final int expenseCents;
}

/// Groups transactions by local calendar day (preserving descending order).
///
/// Only `income` and `expense` contribute to each day's subtotal; `transfer`
/// and `valuation_adjust` are displayed in the group without affecting totals.
List<DailyTransactionGroup> groupTransactionsByDay(
  List<TransactionModel> items,
) {
  final groups = <DateTime, List<TransactionModel>>{};
  for (final item in items) {
    final local = item.occurredAt.toLocal();
    final key = DateTime(local.year, local.month, local.day);
    groups.putIfAbsent(key, () => []).add(item);
  }

  final sortedDates = groups.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final date in sortedDates)
      () {
        final dayItems = groups[date]!;
        var income = 0;
        var expense = 0;
        for (final tx in dayItems) {
          if (tx.isIncome) {
            income += tx.amountCents;
          } else if (tx.isExpense) {
            expense += tx.amountCents;
          }
        }
        return DailyTransactionGroup(
          date: date,
          items: dayItems,
          incomeCents: income,
          expenseCents: expense,
        );
      }(),
  ];
}

class TransactionListPage extends StatefulWidget {
  const TransactionListPage({super.key});

  @override
  State<TransactionListPage> createState() => _TransactionListPageState();
}

class _TransactionListPageState extends State<TransactionListPage> {
  final _keyword = TextEditingController();
  bool _filtersExpanded = false;
  String _selectedPeriod = 'month';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final txProvider = context.read<TransactionProvider>();
      _keyword.text = txProvider.filter.keyword ?? '';
      _selectedPeriod = _detectPeriod(txProvider.filter);
      txProvider.applyFilter(txProvider.filter);
    });
  }

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  String _detectPeriod(TransactionFilter filter) {
    if (filter.startDate == null && filter.endDate == null) return 'all';
    final now = DateTime.now();
    final thisMonthStart = DateTime(now.year, now.month);
    final nextMonthStart = DateTime(now.year, now.month + 1);
    final lastMonthStart = DateTime(now.year, now.month - 1);
    final threeMonthStart = DateTime(now.year, now.month - 2);
    if (filter.startDate == thisMonthStart &&
        filter.endDate == nextMonthStart) {
      return 'month';
    }
    if (filter.startDate == lastMonthStart &&
        filter.endDate == thisMonthStart) {
      return 'last';
    }
    if (filter.startDate == threeMonthStart &&
        filter.endDate == nextMonthStart) {
      return 'three';
    }
    return 'custom';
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
    setState(() => _selectedPeriod = value);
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
    setState(() => _selectedPeriod = 'custom');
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

  bool _isWealthLinked(TransactionModel item, AccountProvider accountProvider) {
    final fromAcc = accountProvider.findById(item.fromAccountId);
    final toAcc = accountProvider.findById(item.toAccountId);
    return (fromAcc?.isWealthManaged ?? false) ||
        (toAcc?.isWealthManaged ?? false);
  }

  Future<void> _confirmDelete(TransactionModel item) async {
    if (item.isValuationAdjust) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('估值校准流水请通过理财校准页重新校准，不支持直接删除。')),
      );
      return;
    }
    if (_isWealthLinked(item, context.read<AccountProvider>())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('定存/理财账户相关流水请前往「理财」页操作，不支持直接删除。')),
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
    if (_isWealthLinked(item, context.read<AccountProvider>())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('定存/理财账户相关流水请前往「理财」页操作，不支持直接编辑。')),
      );
      return;
    }
    await AddTransactionPage.show(context, transaction: item);
  }

  int _activeAdvancedFilterCount(TransactionFilter filter) {
    var count = 0;
    if (filter.type != null) count++;
    if (filter.categoryId != null) count++;
    if (filter.accountId != null) count++;
    if (filter.keyword?.trim().isNotEmpty == true) count++;
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<TransactionProvider>();
    final categories = context.watch<CategoryProvider>().allActive;
    final accountProvider = context.watch<AccountProvider>();
    final accounts = accountProvider.accounts;
    final filter = provider.filter;
    final activeFilterCount = _activeAdvancedFilterCount(filter);
    final groups = groupTransactionsByDay(provider.allTransactions);

    String categoryName(String id) =>
        categories.where((c) => c.id == id).firstOrNull?.name ?? '分类';
    String accountName(String id) =>
        accounts.where((a) => a.id == id).firstOrNull?.displayName ?? '账户';

    return Scaffold(
      appBar: AppBar(
        title: const Text('收支明细'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: () async {
              final categoryProvider = context.read<CategoryProvider>();
              await Future.wait([
                provider.loadAll(),
                accountProvider.load(),
                categoryProvider.load(),
              ]);
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: CenteredPageContent(
        maxWidth: 900,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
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
                              child: ChoiceChip(
                                label: Text(entry.value),
                                showCheckmark: false,
                                selected: _selectedPeriod == entry.key,
                                onSelected: (_) => _setPeriod(entry.key),
                              ),
                            ),
                          ChoiceChip(
                            avatar: const Icon(
                              Icons.date_range_rounded,
                              size: 16,
                            ),
                            showCheckmark: false,
                            selected: _selectedPeriod == 'custom',
                            label: Text(
                              _selectedPeriod == 'custom' &&
                                      filter.startDate != null &&
                                      filter.endDate != null
                                  ? '${DateFormat('MM/dd').format(filter.startDate!)}-${DateFormat('MM/dd').format(filter.endDate!.subtract(const Duration(days: 1)))}'
                                  : '自定义',
                            ),
                            onSelected: (_) => _pickCustomDateRange(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: _filtersExpanded ? '收起筛选' : '筛选与搜索',
                    onPressed: () =>
                        setState(() => _filtersExpanded = !_filtersExpanded),
                    icon: Badge(
                      isLabelVisible: activeFilterCount > 0,
                      label: Text('$activeFilterCount'),
                      child: Icon(
                        _filtersExpanded
                            ? Icons.expand_less_rounded
                            : Icons.tune_rounded,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!_filtersExpanded && activeFilterCount > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (filter.type != null)
                        InputChip(
                          label: Text(TransactionTypes.label(filter.type!)),
                          onDeleted: () => provider.applyFilter(
                            filter.copyWith(clearType: true),
                          ),
                        ),
                      if (filter.categoryId != null)
                        InputChip(
                          label: Text(categoryName(filter.categoryId!)),
                          onDeleted: () => provider.applyFilter(
                            filter.copyWith(clearCategory: true),
                          ),
                        ),
                      if (filter.accountId != null)
                        InputChip(
                          label: Text(accountName(filter.accountId!)),
                          onDeleted: () => provider.applyFilter(
                            filter.copyWith(clearAccount: true),
                          ),
                        ),
                      if (filter.keyword?.trim().isNotEmpty == true)
                        InputChip(
                          label: Text('“${filter.keyword!.trim()}”'),
                          onDeleted: () {
                            _keyword.clear();
                            provider.applyFilter(
                              filter.copyWith(clearKeyword: true),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _filtersExpanded
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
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
                                        DropdownMenuItem(
                                          value: null,
                                          child: Text('全部'),
                                        ),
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
                                          value:
                                              TransactionTypes.valuationAdjust,
                                          child: Text('估值校准'),
                                        ),
                                      ],
                                      onChanged: (value) =>
                                          provider.applyFilter(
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
                                          categories.any(
                                            (c) => c.id == filter.categoryId,
                                          )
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
                                      onChanged: (value) =>
                                          provider.applyFilter(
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
                                          accounts.any(
                                            (a) => a.id == filter.accountId,
                                          )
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
                                      onChanged: (value) =>
                                          provider.applyFilter(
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
                                          icon: const Icon(
                                            Icons.search_rounded,
                                            size: 20,
                                          ),
                                          onPressed: () => provider.applyFilter(
                                            filter.copyWith(
                                              keyword: _keyword.text,
                                              clearKeyword: _keyword.text
                                                  .trim()
                                                  .isEmpty,
                                            ),
                                          ),
                                        ),
                                      ),
                                      onSubmitted: (value) =>
                                          provider.applyFilter(
                                            filter.copyWith(
                                              keyword: value,
                                              clearKeyword: value
                                                  .trim()
                                                  .isEmpty,
                                            ),
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton.icon(
                                  onPressed: () {
                                    _keyword.clear();
                                    setState(() => _selectedPeriod = 'all');
                                    provider.applyFilter(
                                      const TransactionFilter(),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.filter_alt_off_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('清空全部筛选'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: _SummaryBar(summary: provider.filterSummary),
            ),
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
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemCount: groups.length,
                        itemBuilder: (context, groupIndex) {
                          final group = groups[groupIndex];
                          final finance = AppTheme.financeColors(context);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        _formatDayHeader(group.date),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                      const Spacer(),
                                      if (group.incomeCents > 0)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            right: 10,
                                          ),
                                          child: Text(
                                            '收 ${formatAmount(group.incomeCents)}',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: finance.income,
                                                  fontFeatures:
                                                      AppTheme.tabularFigures,
                                                ),
                                          ),
                                        ),
                                      if (group.expenseCents > 0)
                                        Text(
                                          '支 ${formatAmount(group.expenseCents)}',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: finance.expense,
                                                fontFeatures:
                                                    AppTheme.tabularFigures,
                                              ),
                                        ),
                                    ],
                                  ),
                                ),
                                Card(
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    children: [
                                      for (
                                        var i = 0;
                                        i < group.items.length;
                                        i++
                                      ) ...[
                                        TransactionListTile(
                                          transaction: group.items[i],
                                          showFullDate: false,
                                          onTap: () => _edit(group.items[i]),
                                          onDelete:
                                              group
                                                      .items[i]
                                                      .isValuationAdjust ||
                                                  _isWealthLinked(
                                                    group.items[i],
                                                    accountProvider,
                                                  )
                                              ? null
                                              : () => _confirmDelete(
                                                  group.items[i],
                                                ),
                                        ),
                                        if (i < group.items.length - 1)
                                          const Divider(indent: 68),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatDayHeader(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(date.year, date.month, date.day);
  final diff = today.difference(target).inDays;
  final base = DateFormat('MM月dd日').format(target);
  if (diff == 0) return '$base · 今天';
  if (diff == 1) return '$base · 昨天';
  const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  return '$base · ${weekdays[target.weekday - 1]}';
}

class TransactionListTile extends StatelessWidget {
  const TransactionListTile({
    super.key,
    required this.transaction,
    this.onTap,
    this.onDelete,
    this.showFullDate = true,
    this.hideAmounts = false,
  });

  final TransactionModel transaction;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final bool showFullDate;
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);
    final Color amountColor;
    final IconData icon;
    final String title;
    final String amountText;
    final String accountText;

    if (transaction.isExpense) {
      amountColor = finance.expense;
      icon = CategoryIcons.resolve(
        name: transaction.categoryName,
        type: transaction.type,
      );
      title = transaction.categoryName ?? '未分类支出';
      amountText = hideAmounts
          ? '¥ ••••'
          : formatAmount(-transaction.amountCents, signed: true);
      accountText = transaction.fromAccountName ?? '';
    } else if (transaction.isIncome) {
      amountColor = finance.income;
      icon = CategoryIcons.resolve(
        name: transaction.categoryName,
        type: transaction.type,
      );
      title = transaction.categoryName ?? '未分类收入';
      amountText = hideAmounts
          ? '¥ ••••'
          : formatAmount(transaction.amountCents, signed: true);
      accountText = transaction.toAccountName ?? '';
    } else if (transaction.isTransfer) {
      amountColor = finance.transfer;
      icon = Icons.swap_horiz_rounded;
      title = '内部转账';
      amountText = hideAmounts ? '¥ ••••' : formatAmount(transaction.amountCents);
      accountText =
          '${transaction.fromAccountName ?? '账户'} → ${transaction.toAccountName ?? '账户'}';
    } else {
      final isGain = transaction.direction == 'gain';
      amountColor = isGain ? finance.income : finance.warning;
      icon = Icons.tune_rounded;
      title = isGain ? '估值盈余校准' : '估值亏损校准';
      amountText = hideAmounts
          ? '¥ ••••'
          : formatAmount(
              isGain ? transaction.amountCents : -transaction.amountCents,
              signed: true,
            );
      accountText = isGain
          ? (transaction.toAccountName ?? '')
          : (transaction.fromAccountName ?? '');
    }

    final timeText = showFullDate
        ? formatDateTime(transaction.occurredAt)
        : DateFormat('HH:mm').format(transaction.occurredAt);
    final subtitleParts = [
      if (accountText.isNotEmpty) accountText,
      if (transaction.note?.isNotEmpty == true) transaction.note!,
      timeText,
    ];

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: amountColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 20, color: amountColor),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            amountText,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: amountColor,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          subtitleParts.join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      trailing: onDelete == null
          ? null
          : PopupMenuButton<String>(
              icon: Icon(
                Icons.more_vert_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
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
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);

    Widget cell(String label, int cents, Color color) => Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatAmount(cents),
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 14,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );

    return Card(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            cell('日常收入', summary.incomeCents, finance.income),
            Container(
              width: 1,
              height: 26,
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
            ),
            cell('日常支出', summary.expenseCents, finance.expense),
            Container(
              width: 1,
              height: 26,
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
            ),
            cell(
              '收支结余',
              summary.balanceCents,
              summary.balanceCents < 0
                  ? finance.expense
                  : theme.colorScheme.onSurface,
            ),
          ],
        ),
      ),
    );
  }
}
