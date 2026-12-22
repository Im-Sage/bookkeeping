import 'package:flutter/material.dart';

import '../../../core/supabase/supabase_config.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/metric_card.dart';
import '../../../shared/widgets/responsive_shell.dart';
import '../../settings/pages/settings_page.dart';

/// Top-level adaptive workspace shell delivered in Phase 1.
///
/// Phase 2–4 progressively replace placeholder tabs with live Realtime views.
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
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _ensureDefaultCategories();
  }

  /// Calls the idempotent `seed_default_categories` RPC on first sign-in.
  Future<void> _ensureDefaultCategories() async {
    try {
      await SupabaseConfig.client.rpc('seed_default_categories');
    } catch (_) {
      // Schema may not yet be applied on a brand-new project; Phase 2 surfaces
      // explicit error states once cloud repositories are wired.
    }
  }

  void _showPhase2Hint() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('记账、内部转账与实时同步将在 Phase 2 接入。')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final destinations = [
      ShellDestination(
        label: '总览',
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard_rounded,
        builder: (_) => const _DashboardPlaceholderTab(),
      ),
      ShellDestination(
        label: '明细',
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long_rounded,
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('收支与账务明细')),
          body: const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: '明细模块将在 Phase 2 接入',
            subtitle: '将支持收入 / 支出 / 内部转账 / 理财校准筛选、编辑与 Supabase 实时同步。',
          ),
        ),
      ),
      ShellDestination(
        label: '理财',
        icon: Icons.savings_outlined,
        selectedIcon: Icons.savings_rounded,
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('存款与理财')),
          body: const EmptyState(
            icon: Icons.savings_outlined,
            title: '存款与理财模块将在 Phase 3 接入',
            subtitle: '将支持定存/大额存单按天计息、理财一键批量校准及 7/30 天临期预警。',
          ),
        ),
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
          onSignOut: widget.onSignOut,
          themeMode: widget.themeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
        ),
      ),
    ];

    return ResponsiveShell(
      destinations: destinations,
      selectedIndex: _selectedIndex,
      onSelected: (index) => setState(() => _selectedIndex = index),
      onPrimaryAction: _showPhase2Hint,
    );
  }
}

class _DashboardPlaceholderTab extends StatelessWidget {
  const _DashboardPlaceholderTab();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('资产总览')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final crossAxisCount = constraints.maxWidth >= 900 ? 4 : 2;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              GridView.count(
                crossAxisCount: crossAxisCount,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: crossAxisCount == 4 ? 1.55 : 1.45,
                children: const [
                  MetricCard(
                    label: '总资产',
                    value: '¥0.00',
                    subtitle: 'Phase 4 实时聚合',
                    icon: Icons.account_balance_outlined,
                  ),
                  MetricCard(
                    label: '净资产',
                    value: '¥0.00',
                    subtitle: '总资产 - 待还负债',
                    icon: Icons.trending_up_outlined,
                  ),
                  MetricCard(
                    label: '可用流动资金',
                    value: '¥0.00',
                    subtitle: '活期与高流动性资产',
                    icon: Icons.payments_outlined,
                  ),
                  MetricCard(
                    label: '本月净现金流',
                    value: '¥0.00',
                    subtitle: '收入 - 支出',
                    icon: Icons.swap_vert_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Phase 1 底座已就绪',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '已完成 Supabase 鉴权门禁、Light/Dark 主题、整数分与基点工具、'
                        '响应式导航壳层（窄屏底部导航 / 宽屏左侧 NavigationRail）'
                        '以及跨端 file_selector 封装。',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
