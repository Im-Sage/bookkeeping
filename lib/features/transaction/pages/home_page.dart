import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../statistics/pages/statistics_page.dart';
import '../../settings/pages/settings_page.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../transaction_formatters.dart';
import 'add_transaction_page.dart';
import 'transaction_list_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  Future<void> _openAdd(BuildContext context) async {
    await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const AddTransactionPage()));
  }

  Future<void> _openList(BuildContext context) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const TransactionListPage()),
    );
  }

  Future<void> _openStatistics(BuildContext context) async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const StatisticsPage()));
  }

  Future<void> _openSettings(BuildContext context) async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const SettingsPage()));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TransactionProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('简易记账'),
        actions: [
          IconButton(
            onPressed: () => _openStatistics(context),
            tooltip: '统计分析',
            icon: const Icon(Icons.bar_chart_outlined),
          ),
          IconButton(
            onPressed: () => _openList(context),
            tooltip: '全部明细',
            icon: const Icon(Icons.receipt_long_outlined),
          ),
          IconButton(
            onPressed: () => _openSettings(context),
            tooltip: '设置与备份',
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: provider.loadAll,
        child: _buildBody(context, provider),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAdd(context),
        icon: const Icon(Icons.add),
        label: const Text('记一笔'),
      ),
    );
  }

  Widget _buildBody(BuildContext context, TransactionProvider provider) {
    if (provider.isLoading && provider.summary == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (provider.error != null && provider.summary == null) {
      return ListView(
        children: [
          const SizedBox(height: 180),
          const Icon(Icons.error_outline, size: 48),
          const SizedBox(height: 12),
          const Center(child: Text('数据加载失败')),
          Center(
            child: TextButton(
              onPressed: provider.loadAll,
              child: const Text('重试'),
            ),
          ),
        ],
      );
    }
    final summary = provider.summary!;
    final recent = provider.recentTransactions;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.65,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          children: [
            _SummaryCard('今日支出', summary.todayExpenseCents, Colors.red),
            _SummaryCard('本月支出', summary.monthExpenseCents, Colors.orange),
            _SummaryCard('本月收入', summary.monthIncomeCents, Colors.green),
            _SummaryCard(
              '本月结余',
              summary.monthBalanceCents,
              Colors.teal,
              allowNegative: true,
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('最近记录', style: Theme.of(context).textTheme.titleLarge),
            TextButton(
              onPressed: () => _openList(context),
              child: const Text('查看全部'),
            ),
          ],
        ),
        if (recent.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: Text('还没有记录，点击“记一笔”开始吧')),
          )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < recent.length; i++) ...[
                  _TransactionTile(transaction: recent[i]),
                  if (i < recent.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard(
    this.label,
    this.cents,
    this.color, {
    this.allowNegative = false,
  });

  final String label;
  final int cents;
  final Color color;
  final bool allowNegative;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 8),
            FittedBox(
              child: Text(
                formatAmount(allowNegative ? cents : cents.abs()),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: cents < 0 ? Colors.red : color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.transaction});
  final TransactionModel transaction;

  @override
  Widget build(BuildContext context) {
    final signedCents = transaction.isExpense
        ? -transaction.amountCents
        : transaction.amountCents;
    return ListTile(
      leading: CircleAvatar(
        child: Icon(
          transaction.isExpense ? Icons.arrow_upward : Icons.arrow_downward,
        ),
      ),
      title: Text(transaction.categoryName ?? '未分类'),
      subtitle: Text(
        [
          if (transaction.note?.isNotEmpty == true) transaction.note!,
          formatDateTime(transaction.occurredAt),
        ].join(' · '),
      ),
      trailing: Text(
        formatAmount(signedCents, signed: true),
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: transaction.isExpense ? Colors.red : Colors.green,
        ),
      ),
    );
  }
}
