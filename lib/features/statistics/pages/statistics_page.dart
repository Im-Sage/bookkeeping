import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/money_utils.dart';
import '../../../shared/widgets/empty_state.dart';
import '../models/statistics_models.dart';
import '../providers/statistics_provider.dart';

const _statPieColors = <Color>[
  Color(0xFF16877A),
  Color(0xFFE08E2B),
  Color(0xFF2B7BBB),
  Color(0xFFD9534F),
  Color(0xFF7B61FF),
  Color(0xFF26A69A),
  Color(0xFF5C6BC0),
  Color(0xFF8D6E63),
];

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
      appBar: AppBar(
        title: const Text('统计分析'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: provider.load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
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
      return EmptyState(
        icon: Icons.error_outline,
        title: '统计数据加载失败',
        subtitle: '${provider.error}',
        action: FilledButton(
          onPressed: provider.load,
          child: const Text('重试'),
        ),
      );
    }
    final snapshot = provider.snapshot;
    if (snapshot == null) {
      return const EmptyState(
        icon: Icons.bar_chart_outlined,
        title: '暂无统计数据',
        subtitle: '记录日常收入与支出后将自动生成趋势图表。',
      );
    }

    final monthlyChronological = snapshot.monthlyFinances.reversed.toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        _MonthSummary(snapshot: snapshot),
        const SizedBox(height: 20),
        _SectionTitle(title: '本月分类支出排行'),
        const SizedBox(height: 8),
        if (snapshot.categoryExpenses.isEmpty)
          const _EmptyCard(message: '本月还没有支出记录')
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  SizedBox(
                    height: 180,
                    child: PieChart(
                      PieChartData(
                        sectionsSpace: 2,
                        centerSpaceRadius: 36,
                        sections: [
                          for (var i = 0; i < snapshot.categoryExpenses.length; i++)
                            PieChartSectionData(
                              color: _statPieColors[i % _statPieColors.length],
                              value: snapshot.categoryExpenses[i].totalCents
                                  .toDouble(),
                              radius: 44,
                              title: snapshot.monthExpenseCents > 0
                                  ? '${(snapshot.categoryExpenses[i].totalCents * 100 / snapshot.monthExpenseCents).round()}%'
                                  : '',
                              titleStyle: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < snapshot.categoryExpenses.length; i++) ...[
                    _CategoryRow(
                      rank: i + 1,
                      color: _statPieColors[i % _statPieColors.length],
                      stat: snapshot.categoryExpenses[i],
                      monthTotalCents: snapshot.monthExpenseCents,
                    ),
                    if (i < snapshot.categoryExpenses.length - 1)
                      const Divider(height: 1),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 20),
        _SectionTitle(title: '最近 7 天支出'),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _SevenDayBarChart(dailyExpenses: snapshot.dailyExpenses),
                const SizedBox(height: 12),
                for (final stat in snapshot.dailyExpenses)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(DateFormat('MM-dd').format(stat.date)),
                    trailing: Text(formatAmount(stat.totalCents)),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        _SectionTitle(title: '最近 12 个月收支趋势'),
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: _MonthlyLineChart(months: monthlyChronological),
              ),
              const Divider(height: 1),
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

class _SevenDayBarChart extends StatelessWidget {
  const _SevenDayBarChart({required this.dailyExpenses});

  final List<DailyExpenseStat> dailyExpenses;

  @override
  Widget build(BuildContext context) {
    final maxCents = dailyExpenses.fold<int>(
      0,
      (max, item) => item.totalCents > max ? item.totalCents : max,
    );
    if (maxCents == 0) {
      return const SizedBox(
        height: 140,
        child: Center(child: Text('近 7 天暂无支出记录')),
      );
    }
    return SizedBox(
      height: 170,
      child: BarChart(
        BarChartData(
          maxY: (maxCents / 100) * 1.2,
          borderData: FlBorderData(show: false),
          gridData: const FlGridData(show: true, drawVerticalLine: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 48,
                getTitlesWidget: (value, meta) => Text(
                  value.toStringAsFixed(0),
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  final idx = value.toInt();
                  if (idx < 0 || idx >= dailyExpenses.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      DateFormat('MM-dd').format(dailyExpenses[idx].date),
                      style: const TextStyle(fontSize: 10),
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < dailyExpenses.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: dailyExpenses[i].totalCents / 100,
                    color: Theme.of(context).colorScheme.primary,
                    width: 18,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(6),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyLineChart extends StatelessWidget {
  const _MonthlyLineChart({required this.months});

  final List<MonthlyFinanceStat> months;

  @override
  Widget build(BuildContext context) {
    final hasAny = months.any(
      (item) => item.incomeCents > 0 || item.expenseCents > 0,
    );
    if (!hasAny) {
      return const SizedBox(
        height: 150,
        child: Center(child: Text('近 12 个月暂无日常收支记录')),
      );
    }

    return SizedBox(
      height: 190,
      child: LineChart(
        LineChartData(
          borderData: FlBorderData(show: false),
          gridData: const FlGridData(show: true, drawVerticalLine: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 52,
                getTitlesWidget: (value, meta) => Text(
                  value.toStringAsFixed(0),
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 2,
                getTitlesWidget: (value, meta) {
                  final idx = value.toInt();
                  if (idx < 0 || idx >= months.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      DateFormat('MM月').format(months[idx].month),
                      style: const TextStyle(fontSize: 10),
                    ),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              isCurved: true,
              color: Colors.green,
              barWidth: 2.5,
              dotData: const FlDotData(show: false),
              spots: [
                for (var i = 0; i < months.length; i++)
                  FlSpot(i.toDouble(), months[i].incomeCents / 100),
              ],
            ),
            LineChartBarData(
              isCurved: true,
              color: Colors.red,
              barWidth: 2.5,
              dotData: const FlDotData(show: false),
              spots: [
                for (var i = 0; i < months.length; i++)
                  FlSpot(i.toDouble(), months[i].expenseCents / 100),
              ],
            ),
            LineChartBarData(
              isCurved: true,
              color: Theme.of(context).colorScheme.primary,
              barWidth: 2,
              dashArray: const [5, 4],
              dotData: const FlDotData(show: false),
              spots: [
                for (var i = 0; i < months.length; i++)
                  FlSpot(i.toDouble(), months[i].balanceCents / 100),
              ],
            ),
          ],
        ),
      ),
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
  const _CategoryRow({
    required this.rank,
    required this.color,
    required this.stat,
    required this.monthTotalCents,
  });
  final int rank;
  final Color color;
  final CategoryExpenseStat stat;
  final int monthTotalCents;

  @override
  Widget build(BuildContext context) {
    final ratio = monthTotalCents > 0
        ? (stat.totalCents / monthTotalCents).clamp(0.0, 1.0)
        : 0.0;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 15,
        backgroundColor: color.withValues(alpha: 0.16),
        foregroundColor: color,
        child: Text('$rank'),
      ),
      title: Text(stat.categoryName),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: LinearProgressIndicator(
          value: ratio,
          minHeight: 5,
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatAmount(stat.totalCents),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          Text(
            '${(ratio * 100).toStringAsFixed(1)}%',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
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
        const SizedBox(height: 6),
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
