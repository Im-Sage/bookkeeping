import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/money_utils.dart';
import '../../../shared/themes/app_theme.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/page_container.dart';
import '../../account/providers/account_provider.dart';
import '../../transaction/providers/transaction_provider.dart';
import '../models/wealth_holding_model.dart';
import '../providers/wealth_provider.dart';
import 'wealth_calibration_page.dart';
import 'wealth_holding_form_page.dart';

class WealthPage extends StatefulWidget {
  const WealthPage({super.key});

  @override
  State<WealthPage> createState() => _WealthPageState();
}

class _WealthPageState extends State<WealthPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  DateTime _calendarMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _selectedCalendarDay;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<WealthProvider>();
      if (provider.holdings.isEmpty) provider.load();
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _openForm({WealthHoldingModel? existing, String? type}) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WealthHoldingFormPage(
          existing: existing,
          initialProductType: type,
        ),
      ),
    );
  }

  Future<void> _openCalibration() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const WealthCalibrationPage()),
    );
  }

  Future<void> _openRedeem(WealthHoldingModel holding) async {
    final redeemed = await showDialog<bool>(
      context: context,
      builder: (_) => _RedeemHoldingDialog(holding: holding),
    );
    if (redeemed == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('“${holding.productName}”已赎回到账')));
    }
  }

  Future<void> _confirmDelete(WealthHoldingModel holding) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('停用持仓？'),
        content: Text('“${holding.productName}”将被软删除，对应账户余额将自动重新汇总。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('停用'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final wealthProvider = context.read<WealthProvider>();
    final accountProvider = context.read<AccountProvider>();
    final error = await wealthProvider.softDeleteHolding(holding.id);
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    } else {
      await accountProvider.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WealthProvider>();
    final urgent = provider.urgentMaturityCount();
    final soon = provider.soonMaturityCount();

    final header = _WealthOverviewHeader(
      totalValueCents: provider.totalActiveValueCents,
      totalPrincipalCents: provider.totalActivePrincipalCents,
      accruedInterestCents: provider.totalAccruedInterestCents(),
      urgentCount: urgent,
      soonCount: soon,
      includeAccruedInterest: provider.includeAccruedInterest,
      onToggleAccruedInterest: provider.setIncludeAccruedInterest,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('存款与理财'),
        actions: [
          IconButton(
            tooltip: '一键批量校准',
            onPressed: _openCalibration,
            icon: const Icon(Icons.tune_rounded),
          ),
          IconButton(
            tooltip: '新增持仓',
            onPressed: () => _openForm(
              type: _tabs.index == 1
                  ? WealthProductTypes.navWealth
                  : WealthProductTypes.fixedDeposit,
            ),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 4),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            const Tab(text: '定期存款'),
            const Tab(text: '银行理财'),
            Tab(
              text: urgent > 0
                  ? '到期预警 ($urgent)'
                  : (soon > 0 ? '到期预警 ($soon)' : '到期日历'),
            ),
          ],
        ),
      ),
      body: CenteredPageContent(
        maxWidth: 960,
        child: provider.isLoading && provider.holdings.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : provider.error != null && provider.holdings.isEmpty
            ? EmptyState(
                icon: Icons.error_outline,
                title: '持仓加载失败',
                subtitle: '${provider.error}',
                action: FilledButton(
                  onPressed: provider.load,
                  child: const Text('重试'),
                ),
              )
            : TabBarView(
                controller: _tabs,
                children: [
                  _DepositsTab(
                    header: header,
                    deposits: provider.activeDeposits,
                    onRefresh: provider.load,
                    onAdd: () =>
                        _openForm(type: WealthProductTypes.fixedDeposit),
                    onEdit: (item) => _openForm(existing: item),
                    onRedeem: _openRedeem,
                    onDelete: _confirmDelete,
                  ),
                  _WealthProductsTab(
                    header: header,
                    active: provider.activeWealthProducts,
                    history: provider.historyHoldings,
                    onRefresh: provider.load,
                    onAdd: () => _openForm(type: WealthProductTypes.navWealth),
                    onCalibrate: _openCalibration,
                    onEdit: (item) => _openForm(existing: item),
                    onRedeem: _openRedeem,
                    onDelete: _confirmDelete,
                  ),
                  _MaturityCalendarTab(
                    header: header,
                    alerts: provider.sortedMaturityAlerts(),
                    month: _calendarMonth,
                    selectedDay: _selectedCalendarDay,
                    onMonthChanged: (next) => setState(() {
                      _calendarMonth = next;
                      _selectedCalendarDay = null;
                    }),
                    onDaySelected: (day) => setState(() {
                      if (_selectedCalendarDay == day) {
                        _selectedCalendarDay = null;
                      } else {
                        _selectedCalendarDay = day;
                      }
                    }),
                    onRedeem: _openRedeem,
                    onEdit: (item) => _openForm(existing: item),
                  ),
                ],
              ),
      ),
    );
  }
}

class _WealthOverviewHeader extends StatelessWidget {
  const _WealthOverviewHeader({
    required this.totalValueCents,
    required this.totalPrincipalCents,
    required this.accruedInterestCents,
    required this.urgentCount,
    required this.soonCount,
    required this.includeAccruedInterest,
    required this.onToggleAccruedInterest,
  });

  final int totalValueCents;
  final int totalPrincipalCents;
  final int accruedInterestCents;
  final int urgentCount;
  final int soonCount;
  final bool includeAccruedInterest;
  final ValueChanged<bool> onToggleAccruedInterest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);
    final alertColor = urgentCount > 0
        ? finance.expense
        : (soonCount > 0 ? finance.warning : finance.income);

    return Card(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '持仓总市值',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatAmount(totalValueCents),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  height: 34,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.4,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '定存预估应计息',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatAmount(accruedInterestCents, signed: true),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: finance.income,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '本金 ${formatAmount(totalPrincipalCents)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                Text(
                  '·',
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
                Text(
                  urgentCount > 0
                      ? '$urgentCount 项 7 天内/已到期'
                      : (soonCount > 0 ? '$soonCount 项 30 天内到期' : '暂无临期持仓'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: alertColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: const Text('总资产含预估息'),
                  selected: includeAccruedInterest,
                  onSelected: onToggleAccruedInterest,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DepositsTab extends StatelessWidget {
  const _DepositsTab({
    required this.header,
    required this.deposits,
    required this.onRefresh,
    required this.onAdd,
    required this.onEdit,
    required this.onRedeem,
    required this.onDelete,
  });

  final Widget header;
  final List<WealthHoldingModel> deposits;
  final Future<void> Function() onRefresh;
  final VoidCallback onAdd;
  final ValueChanged<WealthHoldingModel> onEdit;
  final ValueChanged<WealthHoldingModel> onRedeem;
  final ValueChanged<WealthHoldingModel> onDelete;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          header,
          const SizedBox(height: 12),
          if (deposits.isEmpty)
            EmptyState(
              icon: Icons.lock_clock_outlined,
              title: '暂无定期存款 / 大额存单',
              subtitle: '录入起息日、到期日与年化利率后，自动按天预估应计利息并提醒临期。',
              action: FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded),
                label: const Text('新增定存 / 存单'),
              ),
            )
          else
            for (final item in deposits) ...[
              _DepositCard(
                holding: item,
                onEdit: () => onEdit(item),
                onRedeem: () => onRedeem(item),
                onDelete: () => onDelete(item),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _DepositCard extends StatelessWidget {
  const _DepositCard({
    required this.holding,
    required this.onEdit,
    required this.onRedeem,
    required this.onDelete,
  });

  final WealthHoldingModel holding;
  final VoidCallback onEdit;
  final VoidCallback onRedeem;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accrued = holding.accruedInterestCents();
    final expected = holding.expectedMaturityInterestCents();
    final progress = holding.termProgress();
    final elapsed = holding.elapsedDays();
    final totalDays = holding.totalTermDays();
    final level = holding.maturityAlertLevel();
    final daysLeft = holding.daysUntilMaturity();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        holding.productName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${holding.accountDisplayName} · ${WealthProductTypes.label(holding.productType)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (level == MaturityAlertLevel.overdue ||
                    level == MaturityAlertLevel.within7Days ||
                    level == MaturityAlertLevel.within30Days)
                  _MaturityBadge(level: level, daysLeft: daysLeft!),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') onEdit();
                    if (value == 'redeem') onRedeem();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('编辑')),
                    PopupMenuItem(value: 'redeem', child: Text('到期赎回')),
                    PopupMenuItem(value: 'delete', child: Text('停用')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MiniMetric(
                    label: '本金',
                    value: formatAmount(holding.principalCents),
                  ),
                ),
                Expanded(
                  child: _MiniMetric(
                    label: '年化利率',
                    value: holding.annualRateBps == null
                        ? '未设'
                        : formatBpsAsPercent(holding.annualRateBps!),
                  ),
                ),
                Expanded(
                  child: _MiniMetric(
                    label: '预估应计利息',
                    value: formatAmount(accrued, signed: true),
                    color: AppTheme.financeColors(context).income,
                  ),
                ),
              ],
            ),
            if (progress != null && elapsed != null && totalDays != null) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '已存 $elapsed / $totalDays 天 (${(progress * 100).round()}%)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                  if (expected > 0)
                    Text(
                      '到期预估总息 ${formatAmount(expected)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                ],
              ),
            ],
            if (holding.startDate != null || holding.maturityDate != null) ...[
              const SizedBox(height: 6),
              Text(
                '起息 ${holding.startDate == null ? '-' : formatDate(holding.startDate!)} · '
                '到期 ${holding.maturityDate == null ? '-' : formatDate(holding.maturityDate!)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WealthProductsTab extends StatelessWidget {
  const _WealthProductsTab({
    required this.header,
    required this.active,
    required this.history,
    required this.onRefresh,
    required this.onAdd,
    required this.onCalibrate,
    required this.onEdit,
    required this.onRedeem,
    required this.onDelete,
  });

  final Widget header;
  final List<WealthHoldingModel> active;
  final List<WealthHoldingModel> history;
  final Future<void> Function() onRefresh;
  final VoidCallback onAdd;
  final VoidCallback onCalibrate;
  final ValueChanged<WealthHoldingModel> onEdit;
  final ValueChanged<WealthHoldingModel> onRedeem;
  final ValueChanged<WealthHoldingModel> onDelete;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          header,
          const SizedBox(height: 12),
          if (active.isEmpty && history.isEmpty)
            EmptyState(
              icon: Icons.savings_outlined,
              title: '暂无银行理财持仓',
              subtitle: '添加活期或净值型银行理财后，可一键批量填入银行 App 最新市值校准盈亏。',
              action: FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded),
                label: const Text('新增银行理财'),
              ),
            )
          else ...[
            if (active.isNotEmpty) ...[
              FilledButton.tonalIcon(
                onPressed: onCalibrate,
                icon: const Icon(Icons.tune_rounded),
                label: Text('一键批量校准（${active.length} 项持有中）'),
              ),
              const SizedBox(height: 12),
              for (final item in active) ...[
                _WealthCard(
                  holding: item,
                  onEdit: () => onEdit(item),
                  onRedeem: () => onRedeem(item),
                  onDelete: () => onDelete(item),
                ),
                const SizedBox(height: 12),
              ],
            ],
            if (history.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '历史已赎回 (${history.length})',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < history.length; i++) ...[
                      ListTile(
                        title: Text(history[i].productName),
                        subtitle: Text(
                          '${history[i].accountDisplayName} · ${WealthHoldingStatuses.label(history[i].status)}',
                        ),
                        trailing: Text(
                          formatAmount(history[i].currentValueCents),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ),
                      if (i < history.length - 1) const Divider(height: 1),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _WealthCard extends StatelessWidget {
  const _WealthCard({
    required this.holding,
    required this.onEdit,
    required this.onRedeem,
    required this.onDelete,
  });

  final WealthHoldingModel holding;
  final VoidCallback onEdit;
  final VoidCallback onRedeem;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final finance = AppTheme.financeColors(context);
    final gain = holding.totalReturnCents;
    final gainColor = gain == 0
        ? null
        : (gain > 0 ? finance.income : finance.expense);
    final level = holding.maturityAlertLevel();
    final daysLeft = holding.daysUntilMaturity();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        holding.productName,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${holding.accountDisplayName} · ${WealthProductTypes.label(holding.productType)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (level == MaturityAlertLevel.overdue ||
                    level == MaturityAlertLevel.within7Days ||
                    level == MaturityAlertLevel.within30Days)
                  _MaturityBadge(level: level, daysLeft: daysLeft!),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') onEdit();
                    if (value == 'redeem') onRedeem();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('编辑')),
                    PopupMenuItem(value: 'redeem', child: Text('赎回')),
                    PopupMenuItem(value: 'delete', child: Text('停用')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MiniMetric(
                    label: '当前市值',
                    value: formatAmount(holding.currentValueCents),
                  ),
                ),
                Expanded(
                  child: _MiniMetric(
                    label: '投入本金',
                    value: formatAmount(holding.principalCents),
                  ),
                ),
                Expanded(
                  child: _MiniMetric(
                    label: '累计盈亏',
                    value: formatAmount(gain, signed: true),
                    color: gainColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '上次校准：${holding.lastCalibratedAt == null ? '未校准' : formatDateTime(holding.lastCalibratedAt!)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MaturityCalendarTab extends StatelessWidget {
  const _MaturityCalendarTab({
    required this.header,
    required this.alerts,
    required this.month,
    required this.selectedDay,
    required this.onMonthChanged,
    required this.onDaySelected,
    required this.onRedeem,
    required this.onEdit,
  });

  final Widget header;
  final List<WealthHoldingModel> alerts;
  final DateTime month;
  final DateTime? selectedDay;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onDaySelected;
  final ValueChanged<WealthHoldingModel> onRedeem;
  final ValueChanged<WealthHoldingModel> onEdit;

  @override
  Widget build(BuildContext context) {
    final visibleAlerts = selectedDay == null
        ? alerts
        : alerts.where((item) {
            final d = item.maturityDate!;
            return d.year == selectedDay!.year &&
                d.month == selectedDay!.month &&
                d.day == selectedDay!.day;
          }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        header,
        const SizedBox(height: 12),
        _MiniMonthCalendar(
          month: month,
          alerts: alerts,
          selectedDay: selectedDay,
          onMonthChanged: onMonthChanged,
          onDaySelected: onDaySelected,
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              selectedDay == null
                  ? '到期提醒（7 天标红置顶 / 30 天橙色）'
                  : '${formatDate(selectedDay!)} 到期持仓',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (selectedDay != null)
              TextButton(
                onPressed: () => onDaySelected(selectedDay!),
                child: const Text('查看全部'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (visibleAlerts.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('暂无设置了到期日的持仓')),
            ),
          )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < visibleAlerts.length; i++) ...[
                  _AlertTile(
                    holding: visibleAlerts[i],
                    onTap: () => onEdit(visibleAlerts[i]),
                    onRedeem: () => onRedeem(visibleAlerts[i]),
                  ),
                  if (i < visibleAlerts.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _MiniMonthCalendar extends StatelessWidget {
  const _MiniMonthCalendar({
    required this.month,
    required this.alerts,
    required this.selectedDay,
    required this.onMonthChanged,
    required this.onDaySelected,
  });

  final DateTime month;
  final List<WealthHoldingModel> alerts;
  final DateTime? selectedDay;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onDaySelected;

  @override
  Widget build(BuildContext context) {
    final firstDay = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday - 1;
    final totalCells = leadingBlanks + daysInMonth;
    final today = DateTime.now();

    final levelByDay = <int, MaturityAlertLevel>{};
    for (final item in alerts) {
      final d = item.maturityDate!;
      if (d.year == month.year && d.month == month.month) {
        final level = item.maturityAlertLevel();
        final prev = levelByDay[d.day];
        if (prev == null || level.index < prev.index) {
          levelByDay[d.day] = level;
        }
      }
    }

    final finance = AppTheme.financeColors(context);
    Color dotColor(MaturityAlertLevel level) {
      switch (level) {
        case MaturityAlertLevel.overdue:
        case MaturityAlertLevel.within7Days:
          return finance.expense;
        case MaturityAlertLevel.within30Days:
          return finance.warning;
        case MaturityAlertLevel.normal:
        case MaturityAlertLevel.none:
          return Theme.of(context).colorScheme.primary;
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () =>
                      onMonthChanged(DateTime(month.year, month.month - 1)),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  '${month.year} 年 ${month.month} 月',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                IconButton(
                  onPressed: () =>
                      onMonthChanged(DateTime(month.year, month.month + 1)),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Row(
              children: const ['一', '二', '三', '四', '五', '六', '日']
                  .map(
                    (label) => Expanded(
                      child: Center(
                        child: Text(
                          label,
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 6),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: totalCells,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: 1.15,
              ),
              itemBuilder: (context, index) {
                if (index < leadingBlanks) return const SizedBox.shrink();
                final day = index - leadingBlanks + 1;
                final date = DateTime(month.year, month.month, day);
                final isToday =
                    date.year == today.year &&
                    date.month == today.month &&
                    date.day == today.day;
                final isSelected =
                    selectedDay != null &&
                    selectedDay!.year == date.year &&
                    selectedDay!.month == date.month &&
                    selectedDay!.day == date.day;
                final level = levelByDay[day];

                return InkWell(
                  onTap: () => onDaySelected(date),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: isSelected
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                      border: isToday
                          ? Border.all(
                              color: Theme.of(context).colorScheme.primary,
                            )
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('$day'),
                        const SizedBox(height: 2),
                        if (level != null)
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: dotColor(level),
                            ),
                          )
                        else
                          const SizedBox(height: 6),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({
    required this.holding,
    required this.onTap,
    required this.onRedeem,
  });

  final WealthHoldingModel holding;
  final VoidCallback onTap;
  final VoidCallback onRedeem;

  @override
  Widget build(BuildContext context) {
    final finance = AppTheme.financeColors(context);
    final level = holding.maturityAlertLevel();
    final daysLeft = holding.daysUntilMaturity()!;
    final color =
        level == MaturityAlertLevel.overdue ||
            level == MaturityAlertLevel.within7Days
        ? finance.expense
        : (level == MaturityAlertLevel.within30Days
              ? finance.warning
              : Theme.of(context).colorScheme.onSurfaceVariant);

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.14),
        foregroundColor: color,
        child: const Icon(Icons.event_note, size: 20),
      ),
      title: Text(holding.productName),
      subtitle: Text(
        '${formatDate(holding.maturityDate!)} · ${formatAmount(holding.currentValueCents)}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MaturityBadge(level: level, daysLeft: daysLeft),
          TextButton(onPressed: onRedeem, child: const Text('赎回')),
        ],
      ),
    );
  }
}

class _MaturityBadge extends StatelessWidget {
  const _MaturityBadge({required this.level, required this.daysLeft});

  final MaturityAlertLevel level;
  final int daysLeft;

  @override
  Widget build(BuildContext context) {
    final finance = AppTheme.financeColors(context);
    final Color color;
    final String text;
    switch (level) {
      case MaturityAlertLevel.overdue:
        color = finance.expense;
        text = '已到期 ${-daysLeft} 天';
      case MaturityAlertLevel.within7Days:
        color = finance.expense;
        text = daysLeft == 0 ? '今日到期' : '剩 $daysLeft 天';
      case MaturityAlertLevel.within30Days:
        color = finance.warning;
        text = '剩 $daysLeft 天';
      case MaturityAlertLevel.normal:
        color = Theme.of(context).colorScheme.primary;
        text = '剩 $daysLeft 天';
      case MaturityAlertLevel.none:
        return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 2),
      Text(
        value,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: color,
          fontFeatures: AppTheme.tabularFigures,
        ),
      ),
    ],
  );
}

class _RedeemHoldingDialog extends StatefulWidget {
  const _RedeemHoldingDialog({required this.holding});

  final WealthHoldingModel holding;

  @override
  State<_RedeemHoldingDialog> createState() => _RedeemHoldingDialogState();
}

class _RedeemHoldingDialogState extends State<_RedeemHoldingDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  String? _targetAccountId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final defaultProceeds =
        widget.holding.currentValueCents + widget.holding.accruedInterestCents();
    _amountController = TextEditingController(
      text: formatCentsPlain(defaultProceeds),
    );
    final checking = context.read<AccountProvider>().checkingAccounts;
    _targetAccountId = checking.firstOrNull?.id;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (!_formKey.currentState!.validate() || _targetAccountId == null) return;
    setState(() => _saving = true);
    final redeemedCents = parseAmountToCents(
      _amountController.text,
      allowZero: true,
    )!;
    final wealthProvider = context.read<WealthProvider>();
    final accountProvider = context.read<AccountProvider>();
    final txProvider = context.read<TransactionProvider>();

    final error = await wealthProvider.redeemHolding(
      holdingId: widget.holding.id,
      redeemedValueCents: redeemedCents,
      targetAccountId: _targetAccountId!,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    await Future.wait([accountProvider.load(), txProvider.loadAll()]);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final checking = context.watch<AccountProvider>().checkingAccounts;
    final parsed = parseAmountToCents(_amountController.text, allowZero: true);
    final delta = parsed == null
        ? null
        : parsed - widget.holding.currentValueCents;

    return AlertDialog(
      title: Text('赎回「${widget.holding.productName}」'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('账面市值：${formatAmount(widget.holding.currentValueCents)}'),
              const SizedBox(height: 12),
              if (checking.isEmpty)
                const Text('请先创建一个活期账户用于接收赎回到账资金')
              else
                DropdownButtonFormField<String>(
                  initialValue: checking.any((a) => a.id == _targetAccountId)
                      ? _targetAccountId
                      : null,
                  decoration: const InputDecoration(labelText: '转入活期账户'),
                  items: [
                    for (final account in checking)
                      DropdownMenuItem(
                        value: account.id,
                        child: Text(
                          account.displayName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _targetAccountId = value),
                ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountController,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  TextInputFormatter.withFunction((oldValue, newValue) {
                    return RegExp(r'^\d*\.?\d{0,2}$').hasMatch(newValue.text)
                        ? newValue
                        : oldValue;
                  }),
                ],
                decoration: const InputDecoration(
                  labelText: '实际到账金额（本息合计）',
                  prefixText: '¥ ',
                ),
                onChanged: (_) => setState(() {}),
                validator: (value) =>
                    parseAmountToCents(value ?? '', allowZero: true) == null
                    ? '请输入有效金额'
                    : null,
              ),
              if (delta != null && delta != 0) ...[
                const SizedBox(height: 8),
                Text(
                  '将自动记录赎回差额：${formatAmount(delta, signed: true)}（valuation_adjust）',
                  style: TextStyle(
                    fontSize: 12,
                    color: delta > 0
                        ? AppTheme.financeColors(context).income
                        : AppTheme.financeColors(context).expense,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _saving || _targetAccountId == null ? null : _confirm,
          child: Text(_saving ? '处理中…' : '确认赎回'),
        ),
      ],
    );
  }
}
