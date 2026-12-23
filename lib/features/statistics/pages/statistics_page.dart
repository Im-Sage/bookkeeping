import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/money_utils.dart';
import '../../../shared/themes/app_theme.dart';
import '../../../shared/utils/category_icons.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/page_container.dart';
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
      appBar: AppBar(
        title: const Text('统计分析'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: provider.load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: provider.load,
        child: _buildBody(context, provider),
      ),
    );
  }

  Widget _buildBody(BuildContext context, StatisticsProvider provider) {
    final theme = Theme.of(context);
    final palette = AppTheme.financeColors(context).chartPalette;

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

    return CenteredPageContent(
      maxWidth: 960,
      child: ListView(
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
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    SizedBox(
                      height: 196,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          PieChart(
                            PieChartData(
                              sectionsSpace: 2,
                              centerSpaceRadius: 54,
                              sections: [
                                for (
                                  var i = 0;
                                  i < snapshot.categoryExpenses.length;
                                  i++
                                )
                                  PieChartSectionData(
                                    color: palette[i % palette.length],
                                    value: snapshot
                                        .categoryExpenses[i]
                                        .totalCents
                                        .toDouble(),
                                    radius: 30,
                                    showTitle:
                                        snapshot.monthExpenseCents > 0 &&
                                        snapshot
                                                    .categoryExpenses[i]
                                                    .totalCents *
                                                100 /
                                                snapshot.monthExpenseCents >=
                                            6,
                                    title: snapshot.monthExpenseCents > 0
                                        ? '${(snapshot.categoryExpenses[i].totalCents * 100 / snapshot.monthExpenseCents).round()}%'
                                        : '',
                                    titleStyle: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '本月支出',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                formatAmount(snapshot.monthExpenseCents),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: AppTheme.tabularFigures,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (
                      var i = 0;
                      i < snapshot.categoryExpenses.length;
                      i++
                    ) ...[
                      _CategoryRow(
                        color: palette[i % palette.length],
                        stat: snapshot.categoryExpenses[i],
                        monthTotalCents: snapshot.monthExpenseCents,
                      ),
                      if (i < snapshot.categoryExpenses.length - 1)
                        const Divider(indent: 52),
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
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  _SevenDayBarChart(dailyExpenses: snapshot.dailyExpenses),
                  const SizedBox(height: 12),
                  const Divider(),
                  for (var i = 0; i < snapshot.dailyExpenses.length; i++) ...[
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        DateFormat('MM月dd日').format(
                          snapshot.dailyExpenses[i].date,
                        ),
                      ),
                      trailing: Text(
                        formatAmount(snapshot.dailyExpenses[i].totalCents),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ),
                    if (i < snapshot.dailyExpenses.length - 1) const Divider(),
                  ],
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
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
                  child: _MonthlyLineChart(months: monthlyChronological),
                ),
                const Divider(),
                for (var i = 0; i < snapshot.monthlyFinances.length; i++) ...[
                  _MonthlyRow(stat: snapshot.monthlyFinances[i]),
                  if (i < snapshot.monthlyFinances.length - 1) const Divider(),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SevenDayBarChart extends StatelessWidget {
  const _SevenDayBarChart({required this.dailyExpenses});

  final List<DailyExpenseStat> dailyExpenses;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxCents = dailyExpenses.fold<int>(
      0,
      (max, item) => item.totalCents > max ? item.totalCents : max,
    );
    if (maxCents == 0) {
      return SizedBox(
        height: 150,
        child: Center(
          child: Text(
            '近 7 天暂无支出记录',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }
    final maxY = (maxCents / 100) * 1.25;

    return SizedBox(
      height: 185,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          borderData: FlBorderData(show: false),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              tooltipBorderRadius: BorderRadius.circular(10),
              getTooltipColor: (_) => theme.colorScheme.inverseSurface,
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final stat = dailyExpenses[group.x];
                return BarTooltipItem(
                  '${DateFormat('MM-dd').format(stat.date)}\n${formatAmount(stat.totalCents)}',
                  TextStyle(
                    color: theme.colorScheme.onInverseSurface,
                    fontSize: 12,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                );
              },
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
              strokeWidth: 1,
              dashArray: const [4, 4],
            ),
          ),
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
                  style: TextStyle(
                    fontSize: 10,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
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
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      DateFormat('MM-dd').format(dailyExpenses[idx].date),
                      style: TextStyle(
                        fontSize: 10,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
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
                    color: theme.colorScheme.primary,
                    width: 18,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(6),
                    ),
                    backDrawRodData: BackgroundBarChartRodData(
                      show: true,
                      toY: maxY,
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.45),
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
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);
    final hasAny = months.any(
      (item) => item.incomeCents > 0 || item.expenseCents > 0,
    );
    if (!hasAny) {
      return SizedBox(
        height: 150,
        child: Center(
          child: Text(
            '近 12 个月暂无日常收支记录',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 16,
          children: [
            _MiniLegend(color: finance.income, label: '收入'),
            _MiniLegend(color: finance.expense, label: '支出'),
            _MiniLegend(color: theme.colorScheme.primary, label: '结余（虚线）'),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 195,
          child: LineChart(
            LineChartData(
              borderData: FlBorderData(show: false),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  tooltipBorderRadius: BorderRadius.circular(10),
                  getTooltipColor: (_) => theme.colorScheme.inverseSurface,
                  getTooltipItems: (spots) => spots.map((spot) {
                    final cents = (spot.y * 100).round();
                    final label = switch (spot.barIndex) {
                      0 => '收入',
                      1 => '支出',
                      _ => '结余',
                    };
                    return LineTooltipItem(
                      '$label ${formatAmount(cents)}',
                      TextStyle(
                        color: theme.colorScheme.onInverseSurface,
                        fontSize: 12,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    );
                  }).toList(),
                ),
              ),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.35,
                  ),
                  strokeWidth: 1,
                  dashArray: const [4, 4],
                ),
              ),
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
                      style: TextStyle(
                        fontSize: 10,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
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
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          DateFormat('MM月').format(months[idx].month),
                          style: TextStyle(
                            fontSize: 10,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  isCurved: true,
                  color: finance.income,
                  barWidth: 2.5,
                  dotData: const FlDotData(show: false),
                  spots: [
                    for (var i = 0; i < months.length; i++)
                      FlSpot(i.toDouble(), months[i].incomeCents / 100),
                  ],
                ),
                LineChartBarData(
                  isCurved: true,
                  color: finance.expense,
                  barWidth: 2.5,
                  dotData: const FlDotData(show: false),
                  spots: [
                    for (var i = 0; i < months.length; i++)
                      FlSpot(i.toDouble(), months[i].expenseCents / 100),
                  ],
                ),
                LineChartBarData(
                  isCurved: true,
                  color: theme.colorScheme.primary,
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
        ),
      ],
    );
  }
}

class _MiniLegend extends StatelessWidget {
  const _MiniLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 4,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _MonthSummary extends StatelessWidget {
  const _MonthSummary({required this.snapshot});
  final StatisticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final finance = AppTheme.financeColors(context);
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: _ValueCard(
            label: '本月支出',
            cents: snapshot.monthExpenseCents,
            color: finance.expense,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ValueCard(
            label: '本月收入',
            cents: snapshot.monthIncomeCents,
            color: finance.income,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ValueCard(
            label: '本月结余',
            cents: snapshot.monthBalanceCents,
            color: snapshot.monthBalanceCents < 0
                ? finance.expense
                : theme.colorScheme.primary,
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
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
        child: Column(
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                formatAmount(cents),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: cents < 0 ? finance.expense : color,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppTheme.tabularFigures,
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
  Widget build(BuildContext context) => Text(
    title,
    style: Theme.of(
      context,
    ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
  );
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Text(
          message,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    ),
  );
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.color,
    required this.stat,
    required this.monthTotalCents,
  });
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
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          CategoryIcons.resolve(name: stat.categoryName, type: 'expense'),
          color: color,
          size: 18,
        ),
      ),
      title: Text(
        stat.categoryName,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 5,
            color: color,
            backgroundColor: Theme.of(
              context,
            ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
          ),
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatAmount(stat.totalCents),
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
          Text(
            '${(ratio * 100).toStringAsFixed(1)}%',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontFeatures: AppTheme.tabularFigures,
            ),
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
  Widget build(BuildContext context) {
    final finance = AppTheme.financeColors(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            child: Text(
              DateFormat('yyyy-MM').format(stat.month),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              alignment: WrapAlignment.end,
              children: [
                Text(
                  '收 ${formatAmount(stat.incomeCents)}',
                  style: TextStyle(
                    color: finance.income,
                    fontSize: 13,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                Text(
                  '支 ${formatAmount(stat.expenseCents)}',
                  style: TextStyle(
                    color: finance.expense,
                    fontSize: 13,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                Text(
                  '余 ${formatAmount(stat.balanceCents)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: stat.balanceCents < 0 ? finance.expense : null,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
