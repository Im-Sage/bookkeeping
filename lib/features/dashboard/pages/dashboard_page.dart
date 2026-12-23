import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/money_utils.dart';
import '../../../shared/themes/app_theme.dart';
import '../../../shared/widgets/page_container.dart';
import '../../account/providers/account_provider.dart';
import '../../category/providers/category_provider.dart';
import '../../transaction/pages/add_transaction_page.dart';
import '../../transaction/pages/transaction_list_page.dart';
import '../../transaction/providers/transaction_provider.dart';
import '../../wealth/providers/wealth_provider.dart';
import '../models/asset_snapshot_model.dart';
import '../providers/dashboard_provider.dart';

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
    final hideAmounts = dashboardProvider.hideAmounts;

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
            tooltip: '刷新数据',
            onPressed: () => _refreshAll(context),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _refreshAll(context),
        child: CenteredPageContent(
          maxWidth: 1160,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final chartsSideBySide = constraints.maxWidth >= 900;

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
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
                      child: _MaturityAlertBanner(
                        urgentCount: urgentCount,
                        soonCount: soonCount,
                        onTap: onOpenWealth,
                      ),
                    ),
                  _NetWorthHeroCard(
                    netWorthCents: displayNetWorth,
                    totalAssetsCents: displayTotalAssets,
                    liquidAssetsCents: snapshot.liquidAssetsCents,
                    liabilitiesCents: snapshot.totalLiabilitiesCents,
                    accruedInterestCents: accruedInterest,
                    includeAccruedInterest:
                        wealthProvider.includeAccruedInterest,
                    hideAmounts: hideAmounts,
                    onToggleHide: dashboardProvider.toggleHideAmounts,
                    onToggleAccruedInterest:
                        wealthProvider.setIncludeAccruedInterest,
                  ),
                  const SizedBox(height: 12),
                  _CashflowQuickActionBar(
                    monthIncomeCents: monthIncome,
                    monthExpenseCents: monthExpense,
                    monthBalanceCents: monthBalance,
                    hideAmounts: hideAmounts,
                    onOpenAccounts: onOpenAccounts,
                    onQuickTransfer: onQuickTransfer,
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
                            hideAmounts: hideAmounts,
                            isRecording: dashboardProvider.isRecording,
                            onRecordSnapshot: () => _recordSnapshot(context),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 2,
                          child: _AssetDistributionCard(
                            slices: slices,
                            mode: dashboardProvider.distributionMode,
                            hideAmounts: hideAmounts,
                            onModeChanged:
                                dashboardProvider.setDistributionMode,
                          ),
                        ),
                      ],
                    )
                  else ...[
                    _NetWorthTrendCard(
                      snapshots: dashboardProvider.snapshots,
                      hideAmounts: hideAmounts,
                      isRecording: dashboardProvider.isRecording,
                      onRecordSnapshot: () => _recordSnapshot(context),
                    ),
                    const SizedBox(height: 14),
                    _AssetDistributionCard(
                      slices: slices,
                      mode: dashboardProvider.distributionMode,
                      hideAmounts: hideAmounts,
                      onModeChanged: dashboardProvider.setDistributionMode,
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '最近记录',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      TextButton(
                        onPressed: onOpenTransactions,
                        child: const Text('查看全部'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (recent.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Center(
                          child: Text(
                            '还没有流水，先创建账户再点击“记一笔”开始吧',
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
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
                              hideAmounts: hideAmounts,
                              onTap: recent[i].isValuationAdjust
                                  ? null
                                  : () => AddTransactionPage.show(
                                      context,
                                      transaction: recent[i],
                                    ),
                            ),
                            if (i < recent.length - 1)
                              const Divider(indent: 68),
                          ],
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MaturityAlertBanner extends StatelessWidget {
  const _MaturityAlertBanner({
    required this.urgentCount,
    required this.soonCount,
    required this.onTap,
  });

  final int urgentCount;
  final int soonCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final finance = AppTheme.financeColors(context);
    final isUrgent = urgentCount > 0;
    final color = isUrgent ? finance.expense : finance.warning;

    return Card(
      color: color.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: color.withValues(alpha: 0.25)),
      ),
      child: ListTile(
        dense: true,
        leading: Icon(Icons.notifications_active_outlined, color: color),
        title: Text(
          isUrgent
              ? '$urgentCount 项存款/理财已到期或 7 天内到期'
              : '$soonCount 项存款/理财将在 30 天内到期',
          style: TextStyle(fontWeight: FontWeight.w600, color: color),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: color),
        onTap: onTap,
      ),
    );
  }
}

class _NetWorthHeroCard extends StatelessWidget {
  const _NetWorthHeroCard({
    required this.netWorthCents,
    required this.totalAssetsCents,
    required this.liquidAssetsCents,
    required this.liabilitiesCents,
    required this.accruedInterestCents,
    required this.includeAccruedInterest,
    required this.hideAmounts,
    required this.onToggleHide,
    required this.onToggleAccruedInterest,
  });

  final int netWorthCents;
  final int totalAssetsCents;
  final int liquidAssetsCents;
  final int liabilitiesCents;
  final int accruedInterestCents;
  final bool includeAccruedInterest;
  final bool hideAmounts;
  final VoidCallback onToggleHide;
  final ValueChanged<bool> onToggleAccruedInterest;

  String _mask(int cents) => hideAmounts ? '¥ ••••••' : formatAmount(cents);

  @override
  Widget build(BuildContext context) {
    final finance = AppTheme.financeColors(context);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [finance.heroStart, finance.heroEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: finance.heroEnd.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  includeAccruedInterest ? '净资产（含预估息）' : '净资产',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: hideAmounts ? '显示金额' : '隐藏金额',
                  onPressed: onToggleHide,
                  icon: Icon(
                    hideAmounts
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                    color: Colors.white.withValues(alpha: 0.88),
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => onToggleAccruedInterest(!includeAccruedInterest),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: includeAccruedInterest
                          ? Colors.white.withValues(alpha: 0.24)
                          : Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(
                          alpha: includeAccruedInterest ? 0.55 : 0.22,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          includeAccruedInterest
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 5),
                        const Text(
                          '含定存预估息',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                _mask(netWorthCents),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ),
            if (includeAccruedInterest && accruedInterestCents > 0) ...[
              const SizedBox(height: 4),
              Text(
                hideAmounts
                    ? '含定存预估应计息 ¥ ••••'
                    : '含定存预估应计息 ${formatAmount(accruedInterestCents, signed: true)}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 12,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _HeroSubMetric(
                      label: '总资产',
                      value: _mask(totalAssetsCents),
                    ),
                  ),
                  _HeroDivider(),
                  Expanded(
                    child: _HeroSubMetric(
                      label: '可用流动资金',
                      value: _mask(liquidAssetsCents),
                    ),
                  ),
                  _HeroDivider(),
                  Expanded(
                    child: _HeroSubMetric(
                      label: '待还负债',
                      value: _mask(liabilitiesCents),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroSubMetric extends StatelessWidget {
  const _HeroSubMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.74),
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      color: Colors.white.withValues(alpha: 0.18),
    );
  }
}

class _CashflowQuickActionBar extends StatelessWidget {
  const _CashflowQuickActionBar({
    required this.monthIncomeCents,
    required this.monthExpenseCents,
    required this.monthBalanceCents,
    required this.hideAmounts,
    required this.onOpenAccounts,
    required this.onQuickTransfer,
  });

  final int monthIncomeCents;
  final int monthExpenseCents;
  final int monthBalanceCents;
  final bool hideAmounts;
  final VoidCallback onOpenAccounts;
  final VoidCallback onQuickTransfer;

  String _mask(int cents, {bool signed = false}) =>
      hideAmounts ? '¥ ••••' : formatAmount(cents, signed: signed);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);
    final totalFlow = monthIncomeCents + monthExpenseCents;
    final incomeRatio = totalFlow > 0
        ? (monthIncomeCents / totalFlow).clamp(0.0, 1.0)
        : 0.5;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 520;
            final summary = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '本月净现金流',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      _mask(monthBalanceCents, signed: true),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppTheme.tabularFigures,
                        color: monthBalanceCents < 0
                            ? finance.expense
                            : finance.income,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: 6,
                    child: Row(
                      children: [
                        if (totalFlow > 0) ...[
                          Expanded(
                            flex: (incomeRatio * 1000).round().clamp(1, 999),
                            child: ColoredBox(color: finance.income),
                          ),
                          Expanded(
                            flex: ((1 - incomeRatio) * 1000).round().clamp(
                              1,
                              999,
                            ),
                            child: ColoredBox(color: finance.expense),
                          ),
                        ] else
                          Expanded(
                            child: ColoredBox(
                              color: theme.colorScheme.surfaceContainerHighest,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 14,
                  children: [
                    Text(
                      '收入 ${_mask(monthIncomeCents)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: finance.income,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                    Text(
                      '支出 ${_mask(monthExpenseCents)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: finance.expense,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ],
            );

            final actions = Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onOpenAccounts,
                  icon: const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 18,
                  ),
                  label: const Text('账户'),
                ),
                OutlinedButton.icon(
                  onPressed: onQuickTransfer,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('转账'),
                ),
              ],
            );

            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [summary, const SizedBox(height: 12), actions],
              );
            }
            return Row(
              children: [
                Expanded(child: summary),
                const SizedBox(width: 20),
                actions,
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
    required this.hideAmounts,
    required this.isRecording,
    required this.onRecordSnapshot,
  });

  final List<AssetSnapshotModel> snapshots;
  final bool hideAmounts;
  final bool isRecording;
  final VoidCallback onRecordSnapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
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
                  icon: const Icon(Icons.camera_alt_outlined, size: 16),
                  label: Text(isRecording ? '记录中…' : '记快照'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (snapshots.isEmpty)
              SizedBox(
                height: 200,
                child: Center(
                  child: Text(
                    '暂无每日快照，点击右上角“记快照”开始沉淀净值曲线',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              )
            else ...[
              Wrap(
                spacing: 16,
                children: [
                  _LegendDot(color: theme.colorScheme.primary, label: '净资产'),
                  _LegendDot(color: finance.transfer, label: '总资产'),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 210,
                child: LineChart(
                  LineChartData(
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
                          reservedSize: 56,
                          getTitlesWidget: (value, meta) => Text(
                            hideAmounts ? '***' : _compactYuan(value),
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
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        tooltipBorderRadius: BorderRadius.circular(10),
                        getTooltipColor: (_) =>
                            theme.colorScheme.inverseSurface,
                        getTooltipItems: (spots) => spots.map((spot) {
                          final cents = (spot.y * 100).round();
                          final label = spot.barIndex == 0 ? '净资产' : '总资产';
                          return LineTooltipItem(
                            '$label ${hideAmounts ? '••••' : formatAmount(cents)}',
                            TextStyle(
                              color: theme.colorScheme.onInverseSurface,
                              fontSize: 12,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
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
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              theme.colorScheme.primary.withValues(alpha: 0.22),
                              theme.colorScheme.primary.withValues(alpha: 0.0),
                            ],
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
                        color: finance.transfer,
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
    required this.hideAmounts,
    required this.onModeChanged,
  });

  final List<AssetSlice> slices;
  final String mode;
  final bool hideAmounts;
  final ValueChanged<String> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.financeColors(context).chartPalette;
    final total = slices.fold<int>(0, (sum, item) => sum + item.cents);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '资产分布',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                SegmentedButton<String>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: const [
                    ButtonSegment(value: 'category', label: Text('类别')),
                    ButtonSegment(value: 'bank', label: Text('银行')),
                  ],
                  selected: {mode},
                  onSelectionChanged: (value) => onModeChanged(value.first),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (slices.isEmpty || total <= 0)
              SizedBox(
                height: 200,
                child: Center(
                  child: Text(
                    '暂无正向资产余额可展示',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              )
            else ...[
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
                          for (var i = 0; i < slices.length; i++)
                            PieChartSectionData(
                              color: palette[i % palette.length],
                              value: slices[i].cents.toDouble(),
                              radius: 30,
                              showTitle: slices[i].cents * 100 / total >= 6,
                              title:
                                  '${(slices[i].cents * 100 / total).round()}%',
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
                          '资产合计',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hideAmounts
                              ? '¥ ••••'
                              : formatAmount(total).replaceFirst('.00', ''),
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
              for (var i = 0; i < slices.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: palette[i % palette.length],
                          borderRadius: BorderRadius.circular(3),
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
                        hideAmounts
                            ? '•••• (${(slices[i].cents * 100 / total).toStringAsFixed(1)}%)'
                            : '${formatAmount(slices[i].cents)} (${(slices[i].cents * 100 / total).toStringAsFixed(1)}%)',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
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

String _compactYuan(double yuan) {
  final abs = yuan.abs();
  if (abs >= 10000) {
    return '${(yuan / 10000).toStringAsFixed(1)}万';
  }
  return yuan.toStringAsFixed(0);
}
