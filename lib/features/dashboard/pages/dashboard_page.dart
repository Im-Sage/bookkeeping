import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/money_utils.dart';
import '../../../shared/widgets/metric_card.dart';
import '../../account/providers/account_provider.dart';
import '../../category/providers/category_provider.dart';
import '../../transaction/pages/add_transaction_page.dart';
import '../../transaction/pages/transaction_list_page.dart';
import '../../transaction/providers/transaction_provider.dart';
import '../../wealth/providers/wealth_provider.dart';
import '../models/asset_snapshot_model.dart';
import '../providers/dashboard_provider.dart';

const _pieColors = <Color>[
  Color(0xFF16877A),
  Color(0xFF2B7BBB),
  Color(0xFFE08E2B),
  Color(0xFF7B61FF),
  Color(0xFF26A69A),
  Color(0xFFD9534F),
  Color(0xFF5C6BC0),
  Color(0xFF8D6E63),
];

class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.bootError,
    required this.onOpenAccounts,
    required this.onOpenTransactions,
    required this.onOpenWealth,
    required this.onQuickTransfer,
  });

  final String? bootError;
  final VoidCallback onOpenAccounts;
  final VoidCallback onOpenTransactions;
  final VoidCallback onOpenWealth;
  final VoidCallback onQuickTransfer;

  Future<void> _recordSnapshot(BuildContext context) async {
    final error = await context.read<DashboardProvider>().recordTodaySnapshot();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error ?? '已记录今日资产快照')),
    );
  }

  Future<void> _refreshAll(BuildContext context) async {
    final accountProvider = context.read<AccountProvider>();
    final txProvider = context.read<TransactionProvider>();
    final categoryProvider = context.read<CategoryProvider>();
    final wealthProvider = context.read<WealthProvider>();
    final dashboardProvider = context.read<DashboardProvider>();
    await Future.wait([
      accountProvider.load(),
      txProvider.loadAll(),
      categoryProvider.load(),
      wealthProvider.load(),
      dashboardProvider.load(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final accountProvider = context.watch<AccountProvider>();
    final txProvider = context.watch<TransactionProvider>();
    final wealthProvider = context.watch<WealthProvider>();
    final dashboardProvider = context.watch<DashboardProvider>();

    final snapshot = accountProvider.balanceSnapshot;
    final accruedInterest = wealthProvider.includeAccruedInterest
        ? wealthProvider.totalAccruedInterestCents()
        : 0;
    final displayTotalAssets = snapshot.totalAssetsCents + accruedInterest;
    final displayNetWorth = snapshot.netWorthCents + accruedInterest;
    final monthBalance = txProvider.summary?.monthBalanceCents ?? 0;
    final monthIncome = txProvider.summary?.monthIncomeCents ?? 0;
    final monthExpense = txProvider.summary?.monthExpenseCents ?? 0;
    final recent = txProvider.recentTransactions;

    final urgentCount = wealthProvider.urgentMaturityCount();
    final soonCount = wealthProvider.soonMaturityCount();

    final slices = DashboardProvider.computeDistributionSlices(
      accounts: accountProvider.accounts,
      mode: dashboardProvider.distributionMode,
      accruedInterestCents: accruedInterest,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('资产总览'),
        actions: [
          IconButton(
            tooltip: '记录今日快照',
            onPressed: dashboardProvider.isRecording
                ? null
                : () => _recordSnapshot(context),
            icon: const Icon(Icons.camera_alt_outlined),
          ),
          IconButton(
            tooltip: '账户管理',
            onPressed: onOpenAccounts,
            icon: const Icon(Icons.account_balance_wallet_outlined),
          ),
          IconButton(
            tooltip: '内部转账',
            onPressed: onQuickTransfer,
            icon: const Icon(Icons.swap_horiz),
          ),
          IconButton(
            tooltip: '刷新数据',
            onPressed: () => _refreshAll(context),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _refreshAll(context),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final metricColumns = constraints.maxWidth >= 900 ? 4 : 2;
            final chartsSideBySide = constraints.maxWidth >= 960;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                if (bootError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          bootError!,
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (urgentCount > 0 || soonCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      color: urgentCount > 0
                          ? Colors.red.withValues(alpha: 0.1)
                          : Colors.orange.withValues(alpha: 0.1),
                      child: ListTile(
                        leading: Icon(
                          Icons.notifications_active_outlined,
                          color: urgentCount > 0 ? Colors.red : Colors.orange,
                        ),
                        title: Text(
                          urgentCount > 0
                              ? '$urgentCount 项存款/理财已到期或 7 天内到期'
                              : '$soonCount 项存款/理财将在 30 天内到期',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: urgentCount > 0 ? Colors.red : Colors.orange,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: onOpenWealth,
                      ),
                    ),
                  ),
                GridView.count(
                  crossAxisCount: metricColumns,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: metricColumns == 4 ? 1.5 : 1.4,
                  children: [
                    MetricCard(
                      label: wealthProvider.includeAccruedInterest
                          ? '总资产（含预估息）'
                          : '总资产',
                      value: formatAmount(displayTotalAssets),
                      subtitle: wealthProvider.includeAccruedInterest
                          ? '含定存应计 ${formatAmount(accruedInterest, signed: true)}'
                          : '${accountProvider.accounts.length} 个活跃账户',
                      icon: Icons.account_balance_outlined,
                    ),
                    MetricCard(
                      label: '净资产',
                      value: formatAmount(displayNetWorth),
                      subtitle:
                          '待还负债 ${formatAmount(snapshot.totalLiabilitiesCents)}',
                      icon: Icons.trending_up_outlined,
                      valueColor: displayNetWorth < 0
                          ? Colors.red
                          : Theme.of(context).colorScheme.primary,
                    ),
                    MetricCard(
                      label: '可用流动资金',
                      value: formatAmount(snapshot.liquidAssetsCents),
                      subtitle: '活期与高流动性账户',
                      icon: Icons.payments_outlined,
                    ),
                    MetricCard(
                      label: '本月净现金流',
                      value: formatAmount(monthBalance, signed: true),
                      subtitle:
                          '收 ${formatAmount(monthIncome)} · 支 ${formatAmount(monthExpense)}',
                      icon: Icons.swap_vert_outlined,
                      valueColor: monthBalance < 0 ? Colors.red : Colors.green,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilterChip(
                      label: const Text('总资产含定存预估应计利息'),
                      selected: wealthProvider.includeAccruedInterest,
                      onSelected: wealthProvider.setIncludeAccruedInterest,
                    ),
                    OutlinedButton.icon(
                      onPressed: onOpenAccounts,
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                      label: const Text('管理账户'),
                    ),
                    OutlinedButton.icon(
                      onPressed: onQuickTransfer,
                      icon: const Icon(Icons.swap_horiz),
                      label: const Text('内部转账 / 还信用卡'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (chartsSideBySide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: _NetWorthTrendCard(
                          snapshots: dashboardProvider.snapshots,
                          isRecording: dashboardProvider.isRecording,
                          onRecordSnapshot: () => _recordSnapshot(context),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: _AssetDistributionCard(
                          slices: slices,
                          mode: dashboardProvider.distributionMode,
                          onModeChanged: dashboardProvider.setDistributionMode,
                        ),
                      ),
                    ],
                  )
                else ...[
                  _NetWorthTrendCard(
                    snapshots: dashboardProvider.snapshots,
                    isRecording: dashboardProvider.isRecording,
                    onRecordSnapshot: () => _recordSnapshot(context),
                  ),
                  const SizedBox(height: 12),
                  _AssetDistributionCard(
                    slices: slices,
                    mode: dashboardProvider.distributionMode,
                    onModeChanged: dashboardProvider.setDistributionMode,
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '最近记录',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    TextButton(
                      onPressed: onOpenTransactions,
                      child: const Text('查看全部'),
                    ),
                  ],
                ),
                if (recent.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('还没有流水，先创建账户再点击“记一笔”开始吧')),
                    ),
                  )
                else
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < recent.length; i++) ...[
                          TransactionListTile(
                            transaction: recent[i],
                            onTap: recent[i].isValuationAdjust
                                ? null
                                : () => Navigator.of(context).push<bool>(
                                    MaterialPageRoute(
                                      builder: (_) => AddTransactionPage(
                                        transaction: recent[i],
                                      ),
                                    ),
                                  ),
                          ),
                          if (i < recent.length - 1) const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NetWorthTrendCard extends StatelessWidget {
  const _NetWorthTrendCard({
    required this.snapshots,
    required this.isRecording,
    required this.onRecordSnapshot,
  });

  final List<AssetSnapshotModel> snapshots;
  final bool isRecording;
  final VoidCallback onRecordSnapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '历史资产与净值趋势',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextButton.icon(
                  onPressed: isRecording ? null : onRecordSnapshot,
                  icon: const Icon(Icons.camera_alt_outlined, size: 18),
                  label: Text(isRecording ? '记录中…' : '记录今日快照'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (snapshots.isEmpty)
              const SizedBox(
                height: 190,
                child: Center(child: Text('暂无每日快照，点击右上角“记录今日快照”开始沉淀净值曲线')),
              )
            else ...[
              Wrap(
                spacing: 16,
                children: [
                  _LegendDot(
                    color: theme.colorScheme.primary,
                    label: '净资产',
                  ),
                  const _LegendDot(color: Color(0xFF2B7BBB), label: '总资产'),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 200,
                child: LineChart(
                  LineChartData(
                    gridData: const FlGridData(show: true, drawVerticalLine: false),
                    borderData: FlBorderData(show: false),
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
                          reservedSize: 58,
                          getTitlesWidget: (value, meta) => Text(
                            _compactYuan(value),
                            style: const TextStyle(fontSize: 10),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: snapshots.length > 6
                              ? (snapshots.length / 5).ceilToDouble()
                              : 1,
                          getTitlesWidget: (value, meta) {
                            final idx = value.toInt();
                            if (idx < 0 || idx >= snapshots.length) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                DateFormat(
                                  'MM-dd',
                                ).format(snapshots[idx].snapshotDate),
                                style: const TextStyle(fontSize: 10),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        getTooltipItems: (spots) => spots.map((spot) {
                          final cents = (spot.y * 100).round();
                          final label = spot.barIndex == 0 ? '净资产' : '总资产';
                          return LineTooltipItem(
                            '$label ${formatAmount(cents)}',
                            const TextStyle(color: Colors.white, fontSize: 12),
                          );
                        }).toList(),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        isCurved: snapshots.length > 2,
                        color: theme.colorScheme.primary,
                        barWidth: 3,
                        dotData: FlDotData(show: snapshots.length <= 15),
                        belowBarData: BarAreaData(
                          show: true,
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.12,
                          ),
                        ),
                        spots: [
                          for (var i = 0; i < snapshots.length; i++)
                            FlSpot(
                              i.toDouble(),
                              snapshots[i].netWorthCents / 100,
                            ),
                        ],
                      ),
                      LineChartBarData(
                        isCurved: snapshots.length > 2,
                        color: const Color(0xFF2B7BBB),
                        barWidth: 2,
                        dotData: FlDotData(show: snapshots.length <= 15),
                        spots: [
                          for (var i = 0; i < snapshots.length; i++)
                            FlSpot(
                              i.toDouble(),
                              snapshots[i].totalAssetsCents / 100,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AssetDistributionCard extends StatelessWidget {
  const _AssetDistributionCard({
    required this.slices,
    required this.mode,
    required this.onModeChanged,
  });

  final List<AssetSlice> slices;
  final String mode;
  final ValueChanged<String> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final total = slices.fold<int>(0, (sum, item) => sum + item.cents);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '资产分布',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'category', label: Text('按类别')),
                    ButtonSegment(value: 'bank', label: Text('按银行')),
                  ],
                  selected: {mode},
                  onSelectionChanged: (value) => onModeChanged(value.first),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (slices.isEmpty || total <= 0)
              const SizedBox(
                height: 190,
                child: Center(child: Text('暂无正向资产余额可展示')),
              )
            else ...[
              SizedBox(
                height: 180,
                child: PieChart(
                  PieChartData(
                    sectionsSpace: 2,
                    centerSpaceRadius: 42,
                    sections: [
                      for (var i = 0; i < slices.length; i++)
                        PieChartSectionData(
                          color: _pieColors[i % _pieColors.length],
                          value: slices[i].cents.toDouble(),
                          radius: 44,
                          title:
                              '${(slices[i].cents * 100 / total).round()}%',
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
              for (var i = 0; i < slices.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: _pieColors[i % _pieColors.length],
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          slices[i].label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${formatAmount(slices[i].cents)} (${(slices[i].cents * 100 / total).toStringAsFixed(1)}%)',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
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

String _compactYuan(double yuan) {
  final abs = yuan.abs();
  if (abs >= 10000) {
    return '${(yuan / 10000).toStringAsFixed(1)}万';
  }
  return yuan.toStringAsFixed(0);
}
