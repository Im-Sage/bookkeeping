import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/supabase/realtime_sync_service.dart';
import '../../../core/supabase/supabase_config.dart';
import '../../../shared/widgets/responsive_shell.dart';
import '../../account/pages/account_manage_page.dart';
import '../../account/providers/account_provider.dart';
import '../../category/providers/category_provider.dart';
import '../../settings/pages/settings_page.dart';
import '../../statistics/pages/statistics_page.dart';
import '../../statistics/providers/statistics_provider.dart';
import '../../transaction/models/transaction_model.dart';
import '../../transaction/pages/add_transaction_page.dart';
import '../../transaction/pages/transaction_list_page.dart';
import '../../transaction/providers/transaction_provider.dart';
import '../../wealth/pages/wealth_page.dart';
import '../../wealth/providers/wealth_provider.dart';
import '../providers/dashboard_provider.dart';
import 'dashboard_page.dart';

/// Top-level adaptive workspace shell with full Supabase Realtime sync.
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
    final dashboardProvider = context.read<DashboardProvider>();
    final statisticsProvider = context.read<StatisticsProvider>();
    try {
      await SupabaseConfig.client.rpc('seed_default_categories');
    } catch (error) {
      if (mounted) {
        setState(() => _bootError = '初始化默认分类失败（请确认已执行 schema.sql）：$error');
      }
    }
    if (!mounted) return;
    await Future.wait([
      categoryProvider.load(),
      accountProvider.load(),
      txProvider.loadAll(),
      wealthProvider.load(),
      dashboardProvider.load(),
      statisticsProvider.load(),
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
          if (mounted) {
            context.read<TransactionProvider>().loadAll();
            context.read<StatisticsProvider>().load();
          }
        },
        onWealthHoldingsChanged: () {
          if (mounted) context.read<WealthProvider>().load();
        },
        onAssetSnapshotsChanged: () {
          if (mounted) context.read<DashboardProvider>().load();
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
    context.read<DashboardProvider>().reset();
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
        builder: (_) => DashboardPage(
          bootError: _bootError,
          onOpenAccounts: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => const AccountManagePage()),
          ),
          onOpenTransactions: () => setState(() => _selectedIndex = 1),
          onOpenWealth: () => setState(() => _selectedIndex = 2),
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
        builder: (_) => const StatisticsPage(),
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
