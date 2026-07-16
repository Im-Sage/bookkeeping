import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../transaction/transaction_formatters.dart';
import '../models/statistics_models.dart';
import '../providers/statistics_provider.dart';

class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key});

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<StatisticsProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StatisticsProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('统计分析')),
      body: RefreshIndicator(
        onRefresh: provider.load,
        child: _buildBody(context, provider),
      ),
    );
  }

  Widget _buildBody(BuildContext context, StatisticsProvider provider) {
    if (provider.isLoading && provider.snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (provider.error != null && provider.snapshot == null) {
      return ListView(
        children: [
          const SizedBox(height: 180),
          const Icon(Icons.error_outline, size: 48),
          const SizedBox(height: 12),
          const Center(child: Text('统计数据加载失败')),
          Center(
            child: TextButton(
              onPressed: provider.load,
              child: const Text('重试'),
            ),
          ),
        ],
      );
    }
    final snapshot = provider.snapshot!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _MonthSummary(snapshot: snapshot),
        const SizedBox(height: 24),
        _SectionTitle(title: '本月分类支出排行'),
        const SizedBox(height: 8),
        if (snapshot.categoryExpenses.isEmpty)
          const _EmptyCard(message: '本月还没有支出记录')
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < snapshot.categoryExpenses.length; i++) ...[
                  _CategoryRow(rank: i + 1, stat: snapshot.categoryExpenses[i]),
                  if (i < snapshot.categoryExpenses.length - 1)
                    const Divider(height: 1),
                ],
              ],
            ),
          ),
        const SizedBox(height: 24),
        _SectionTitle(title: '最近 7 天支出'),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: snapshot.dailyExpenses
                .map(
                  (stat) => ListTile(
                    dense: true,
                    title: Text(DateFormat('MM-dd').format(stat.date)),
                    trailing: Text(formatAmount(stat.totalCents)),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: 24),
        _SectionTitle(title: '最近 12 个月收支'),
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < snapshot.monthlyFinances.length; i++) ...[
                _MonthlyRow(stat: snapshot.monthlyFinances[i]),
                if (i < snapshot.monthlyFinances.length - 1)
                  const Divider(height: 1),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _MonthSummary extends StatelessWidget {
  const _MonthSummary({required this.snapshot});
  final StatisticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ValueCard(
            label: '本月支出',
            cents: snapshot.monthExpenseCents,
            color: Colors.red,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ValueCard(
            label: '本月收入',
            cents: snapshot.monthIncomeCents,
            color: Colors.green,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ValueCard(
            label: '本月结余',
            cents: snapshot.monthBalanceCents,
            color: Colors.teal,
          ),
        ),
      ],
    );
  }
}

class _ValueCard extends StatelessWidget {
  const _ValueCard({
    required this.label,
    required this.cents,
    required this.color,
  });
  final String label;
  final int cents;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
        child: Column(
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 6),
            FittedBox(
              child: Text(
                formatAmount(cents),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: cents < 0 ? Colors.red : color,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) =>
      Text(title, style: Theme.of(context).textTheme.titleLarge);
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Center(child: Text(message)),
    ),
  );
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.rank, required this.stat});
  final int rank;
  final CategoryExpenseStat stat;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: CircleAvatar(radius: 15, child: Text('$rank')),
    title: Text(stat.categoryName),
    trailing: Text(
      formatAmount(stat.totalCents),
      style: const TextStyle(fontWeight: FontWeight.bold),
    ),
  );
}

class _MonthlyRow extends StatelessWidget {
  const _MonthlyRow({required this.stat});
  final MonthlyFinanceStat stat;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          DateFormat('yyyy-MM').format(stat.month),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            Text(
              '收入 ${formatAmount(stat.incomeCents)}',
              style: const TextStyle(color: Colors.green),
            ),
            Text(
              '支出 ${formatAmount(stat.expenseCents)}',
              style: const TextStyle(color: Colors.red),
            ),
            Text('结余 ${formatAmount(stat.balanceCents)}'),
          ],
        ),
      ],
    ),
  );
}
