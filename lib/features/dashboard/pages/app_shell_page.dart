import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/supabase/realtime_sync_service.dart';
import '../../../core/supabase/supabase_config.dart';
import '../../../core/utils/money_utils.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/metric_card.dart';
import '../../../shared/widgets/responsive_shell.dart';
import '../../account/pages/account_manage_page.dart';
import '../../account/providers/account_provider.dart';
import '../../category/providers/category_provider.dart';
import '../../settings/pages/settings_page.dart';
import '../../transaction/models/transaction_model.dart';
import '../../transaction/pages/add_transaction_page.dart';
import '../../transaction/pages/transaction_list_page.dart';
import '../../transaction/providers/transaction_provider.dart';
import '../../wealth/pages/wealth_page.dart';
import '../../wealth/providers/wealth_provider.dart';

/// Top-level adaptive workspace shell with Supabase Realtime synchronization.
class AppShellPage extends StatefulWidget {
  const AppShellPage({
    super.key,
    required this.userEmail,
    required this.onSignOut,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  final String userEmail;
  final Future<void> Function() onSignOut;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  State<AppShellPage> createState() => _AppShellPageState();
}

class _AppShellPageState extends State<AppShellPage> {
  final _realtimeSync = RealtimeSyncService();
  int _selectedIndex = 0;
  String? _bootError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrapWorkspace());
  }

  @override
  void dispose() {
    _realtimeSync.unsubscribe();
    super.dispose();
  }

  Future<void> _bootstrapWorkspace() async {
    final categoryProvider = context.read<CategoryProvider>();
    final accountProvider = context.read<AccountProvider>();
    final txProvider = context.read<TransactionProvider>();
    final wealthProvider = context.read<WealthProvider>();
    try {
      await SupabaseConfig.client.rpc('seed_default_categories');
    } catch (error) {
      if (mounted) setState(() => _bootError = '初始化默认分类失败（请确认已执行 schema.sql）：$error');
    }
    if (!mounted) return;
    await Future.wait([
      categoryProvider.load(),
      accountProvider.load(),
      txProvider.loadAll(),
      wealthProvider.load(),
    ]);
    final userId = SupabaseConfig.client.auth.currentUser?.id;
    if (userId != null && mounted) {
      _realtimeSync.subscribe(
        userId: userId,
        onCategoriesChanged: () {
          if (mounted) context.read<CategoryProvider>().load();
        },
        onAccountsChanged: () {
          if (mounted) context.read<AccountProvider>().load();
        },
        onTransactionsChanged: () {
          if (mounted) context.read<TransactionProvider>().loadAll();
        },
        onWealthHoldingsChanged: () {
          if (mounted) context.read<WealthProvider>().load();
        },
      );
    }
  }

  Future<void> _handleSignOut() async {
    await _realtimeSync.unsubscribe();
    if (!mounted) return;
    context.read<CategoryProvider>().reset();
    context.read<AccountProvider>().reset();
    context.read<TransactionProvider>().reset();
    context.read<WealthProvider>().reset();
    await widget.onSignOut();
  }

  void _openAddTransaction({String? initialType}) {
    Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddTransactionPage(initialType: initialType),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final destinations = [
      ShellDestination(
        label: '总览',
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard_rounded,
        builder: (_) => _OverviewTab(
          bootError: _bootError,
          onOpenAccounts: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => const AccountManagePage()),
          ),
          onOpenTransactions: () => setState(() => _selectedIndex = 1),
          onQuickTransfer: () =>
              _openAddTransaction(initialType: TransactionTypes.transfer),
        ),
      ),
      ShellDestination(
        label: '明细',
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long_rounded,
        builder: (_) => const TransactionListPage(),
      ),
      ShellDestination(
        label: '理财',
        icon: Icons.savings_outlined,
        selectedIcon: Icons.savings_rounded,
        builder: (_) => const WealthPage(),
      ),
      ShellDestination(
        label: '统计',
        icon: Icons.bar_chart_outlined,
        selectedIcon: Icons.bar_chart_rounded,
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('统计分析')),
          body: const EmptyState(
            icon: Icons.bar_chart_outlined,
            title: '统计与图表将在 Phase 4 接入',
            subtitle: '将接入 fl_chart 分类排行、近 7 天支出柱状图及近 12 个月收支趋势。',
          ),
        ),
      ),
      ShellDestination(
        label: '设置',
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
        builder: (_) => SettingsPage(
          userEmail: widget.userEmail,
          onSignOut: _handleSignOut,
          themeMode: widget.themeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
        ),
      ),
    ];

    return ResponsiveShell(
      destinations: destinations,
      selectedIndex: _selectedIndex,
      onSelected: (index) => setState(() => _selectedIndex = index),
      onPrimaryAction: _openAddTransaction,
    );
  }
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({
    required this.bootError,
    required this.onOpenAccounts,
    required this.onOpenTransactions,
    required this.onQuickTransfer,
  });

  final String? bootError;
  final VoidCallback onOpenAccounts;
  final VoidCallback onOpenTransactions;
  final VoidCallback onQuickTransfer;

  @override
  Widget build(BuildContext context) {
    final accountProvider = context.watch<AccountProvider>();
    final txProvider = context.watch<TransactionProvider>();
    final wealthProvider = context.watch<WealthProvider>();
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('资产总览'),
        actions: [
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
            onPressed: () async {
              final categoryProvider = context.read<CategoryProvider>();
              await Future.wait([
                accountProvider.load(),
                txProvider.loadAll(),
                categoryProvider.load(),
              ]);
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => Future.wait([
          accountProvider.load(),
          txProvider.loadAll(),
          context.read<CategoryProvider>().load(),
        ]),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount = constraints.maxWidth >= 900 ? 4 : 2;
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
                GridView.count(
                  crossAxisCount: crossAxisCount,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: crossAxisCount == 4 ? 1.5 : 1.4,
                  children: [
                    MetricCard(
                      label: wealthProvider.includeAccruedInterest
                          ? '总资产（含预估利息）'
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
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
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
