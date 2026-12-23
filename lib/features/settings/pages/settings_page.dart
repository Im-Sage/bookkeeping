import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/supabase/supabase_config.dart';
import '../../../core/utils/file_io_service.dart';
import '../../../core/utils/money_utils.dart';
import '../../../shared/themes/app_theme.dart';
import '../../../shared/widgets/page_container.dart';
import '../../account/models/account_model.dart';
import '../../account/pages/account_manage_page.dart';
import '../../account/providers/account_provider.dart';
import '../../category/pages/category_manage_page.dart';
import '../../category/providers/category_provider.dart';
import '../../dashboard/providers/dashboard_provider.dart';
import '../../statistics/providers/statistics_provider.dart';
import '../../transaction/providers/transaction_provider.dart';
import '../../wealth/providers/wealth_provider.dart';
import '../repositories/backup_repository.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    this.userEmail,
    this.onSignOut,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
  });

  final String? userEmail;
  final Future<void> Function()? onSignOut;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _backupRepository = BackupRepository();
  final _fileIo = const FileIoService();
  bool _isBusy = false;

  Future<void> _exportJsonBackup() async {
    setState(() => _isBusy = true);
    try {
      final backup = await _backupRepository.createBackup();
      if (!mounted) return;
      final savedPath = await _fileIo.saveFileBytes(
        fileName: backup.fileName,
        bytes: backup.bytes,
        mimeType: backup.mimeType,
        typeLabel: 'JSON',
        extensions: [backup.extension],
      );
      if (mounted && savedPath != null) _showMessage('全量 JSON 备份已保存');
    } catch (error) {
      if (mounted) _showMessage('导出失败：$error', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _exportCsvBackup() async {
    setState(() => _isBusy = true);
    try {
      final export = await _backupRepository.createTransactionsCsv();
      if (!mounted) return;
      final savedPath = await _fileIo.saveFileBytes(
        fileName: export.fileName,
        bytes: export.bytes,
        mimeType: export.mimeType,
        typeLabel: 'CSV',
        extensions: [export.extension],
      );
      if (mounted && savedPath != null) _showMessage('交易流水 CSV 已保存');
    } catch (error) {
      if (mounted) _showMessage('导出失败：$error', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _importLegacyBackup() async {
    try {
      final picked = await _fileIo.pickJsonFile();
      if (picked == null || !mounted) return;
      final validated = _backupRepository.decodeAndValidateBytes(picked.bytes);
      final userId = SupabaseConfig.client.auth.currentUser?.id;
      if (userId == null) {
        _showMessage('请先登录后再导入备份', isError: true);
        return;
      }

      final accountProvider = context.read<AccountProvider>();
      if (accountProvider.accounts.isEmpty) {
        await accountProvider.load();
      }
      if (!mounted) return;

      final options = await showDialog<({String? accountId, bool recalc})>(
        context: context,
        builder: (_) => _LegacyMigrationDialog(
          fileName: picked.name,
          backup: validated,
        ),
      );
      if (options == null || !mounted) return;

      setState(() => _isBusy = true);
      final result = await _backupRepository.importLegacyBackup(
        backup: validated,
        userId: userId,
        defaultAccountId: options.accountId,
        recalculateBalance: options.recalc,
      );
      await _refreshAll();
      if (mounted) {
        final balanceNote = options.recalc
            ? '，活期余额调整 ${formatAmount(result.balanceDeltaCents, signed: true)}'
            : '，活期余额保持不变';
        _showMessage(
          '迁移完成：分类新增 ${result.categoriesInserted} / 复用 ${result.categoriesReused}，'
          '流水新增 ${result.transactionsInserted} / 跳过重复 ${result.transactionsSkipped}'
          '$balanceNote',
        );
      }
    } on BackupFormatException catch (error) {
      if (mounted) _showMessage('备份格式错误：${error.message}', isError: true);
    } catch (error) {
      if (mounted) _showMessage('导入失败：$error', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _signOut() async {
    final onSignOut = widget.onSignOut;
    if (onSignOut == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录？'),
        content: const Text('退出后需重新输入邮箱与密码以访问云端资产数据。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('退出登录'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isBusy = true);
    try {
      await onSignOut();
    } catch (error) {
      if (mounted) _showMessage('退出失败：$error', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      context.read<CategoryProvider>().load(),
      context.read<AccountProvider>().load(),
      context.read<TransactionProvider>().loadAll(),
      context.read<WealthProvider>().load(),
      context.read<DashboardProvider>().load(),
      context.read<StatisticsProvider>().load(),
    ]);
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);

    Widget sectionLabel(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    Widget leadingIcon(IconData icon, {Color? color}) {
      final accent = color ?? theme.colorScheme.primary;
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, size: 20, color: accent),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('设置与备份')),
      body: CenteredPageContent(
        maxWidth: 760,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          children: [
            if (_isBusy)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: LinearProgressIndicator(),
              ),
            if (widget.userEmail != null) ...[
              sectionLabel('云端账号'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ListTile(
                      leading: leadingIcon(Icons.person_outline_rounded),
                      title: Text(
                        widget.userEmail!,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text('Supabase Realtime 双向同步已启用'),
                    ),
                    if (widget.onSignOut != null) ...[
                      const Divider(indent: 66),
                      ListTile(
                        enabled: !_isBusy,
                        leading: leadingIcon(
                          Icons.logout_rounded,
                          color: finance.expense,
                        ),
                        title: Text(
                          '退出登录',
                          style: TextStyle(color: finance.expense),
                        ),
                        onTap: _signOut,
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (widget.onThemeModeChanged != null) ...[
              sectionLabel('外观'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text('跟随系统'),
                          icon: Icon(Icons.brightness_auto_outlined),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text('浅色'),
                          icon: Icon(Icons.light_mode_outlined),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text('深色'),
                          icon: Icon(Icons.dark_mode_outlined),
                        ),
                      ],
                      selected: {widget.themeMode},
                      onSelectionChanged: (value) =>
                          widget.onThemeModeChanged!(value.first),
                    ),
                  ),
                ),
              ),
            ],
            sectionLabel('基础配置'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    enabled: !_isBusy,
                    leading: leadingIcon(Icons.account_balance_wallet_outlined),
                    title: const Text('账户管理'),
                    subtitle: const Text('活期现金流、定期存款、银行理财、短期负债'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const AccountManagePage(),
                      ),
                    ),
                  ),
                  const Divider(indent: 66),
                  ListTile(
                    enabled: !_isBusy,
                    leading: leadingIcon(Icons.category_outlined),
                    title: const Text('分类管理'),
                    subtitle: const Text('新增、修改、图标设置、排序或停用'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const CategoryManagePage(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            sectionLabel('数据迁移与备份'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    enabled: !_isBusy,
                    leading: leadingIcon(
                      Icons.download_outlined,
                      color: finance.transfer,
                    ),
                    title: const Text('导入旧版 JSON 备份'),
                    subtitle: const Text('增量合并至 Supabase，自动去重分类与流水'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _importLegacyBackup,
                  ),
                  const Divider(indent: 66),
                  ListTile(
                    enabled: !_isBusy,
                    leading: leadingIcon(
                      Icons.upload_file_outlined,
                      color: finance.income,
                    ),
                    title: const Text('导出全量 JSON 备份'),
                    subtitle: const Text('导出全部 5 张云端数据表（基于 file_selector）'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _exportJsonBackup,
                  ),
                  const Divider(indent: 66),
                  ListTile(
                    enabled: !_isBusy,
                    leading: leadingIcon(
                      Icons.table_chart_outlined,
                      color: finance.warning,
                    ),
                    title: const Text('导出交易流水 CSV'),
                    subtitle: const Text('含 UTF-8 BOM，Excel 可直接打开中文不乱码'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _exportCsvBackup,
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

class _LegacyMigrationDialog extends StatefulWidget {
  const _LegacyMigrationDialog({
    required this.fileName,
    required this.backup,
  });

  final String fileName;
  final ValidatedLegacyBackup backup;

  @override
  State<_LegacyMigrationDialog> createState() => _LegacyMigrationDialogState();
}

class _LegacyMigrationDialogState extends State<_LegacyMigrationDialog> {
  String? _selectedAccountId;
  bool _recalculateBalance = false;
  bool _creatingAccount = false;

  @override
  void initState() {
    super.initState();
    final checking = context.read<AccountProvider>().checkingAccounts;
    _selectedAccountId = checking.firstOrNull?.id;
  }

  Future<void> _createDefaultChecking() async {
    setState(() => _creatingAccount = true);
    final result = await context.read<AccountProvider>().create(
      name: '历史迁移活期账户',
      type: AccountTypes.cashChecking,
      balanceCents: 0,
      isLiquid: true,
    );
    if (!mounted) return;
    setState(() {
      _creatingAccount = false;
      if (result.account != null) _selectedAccountId = result.account!.id;
    });
    if (result.error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.error!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final checkingAccounts = context.watch<AccountProvider>().checkingAccounts;
    final needsAccount = widget.backup.transactions.isNotEmpty;
    final earliest = widget.backup.earliestOccurredAt;
    final latest = widget.backup.latestOccurredAt;

    return AlertDialog(
      title: const Text('确认增量迁移旧版备份'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('文件：${widget.fileName}'),
              const SizedBox(height: 8),
              Text(
                '• 分类：${widget.backup.categories.length} 条（同名未删分类自动复用）\n'
                '• 有效流水：${widget.backup.activeTransactionCount} 条\n'
                '• 已删流水：${widget.backup.deletedTransactionCount} 条（保留软删除状态）'
                '${earliest != null && latest != null ? '\n• 时间跨度：${formatDate(earliest)} ~ ${formatDate(latest)}' : ''}',
              ),
              if (needsAccount) ...[
                const SizedBox(height: 16),
                if (checkingAccounts.isEmpty)
                  OutlinedButton.icon(
                    onPressed: _creatingAccount
                        ? null
                        : _createDefaultChecking,
                    icon: const Icon(Icons.add),
                    label: Text(
                      _creatingAccount ? '创建中…' : '新建默认活期账户（余额 ¥0.00）',
                    ),
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue:
                        checkingAccounts.any((a) => a.id == _selectedAccountId)
                        ? _selectedAccountId
                        : checkingAccounts.first.id,
                    decoration: const InputDecoration(labelText: '挂载到活期账户'),
                    items: [
                      for (final account in checkingAccounts)
                        DropdownMenuItem(
                          value: account.id,
                          child: Text(
                            '${account.displayName} (${formatAmount(account.balanceCents)})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _selectedAccountId = value),
                  ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('按历史有效流水重算该账户余额'),
                  subtitle: const Text('默认关闭：仅导入流水，不改写已核对好的银行余额。'),
                  value: _recalculateBalance,
                  onChanged: (value) =>
                      setState(() => _recalculateBalance = value),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: needsAccount && _selectedAccountId == null
              ? null
              : () => Navigator.pop(context, (
                  accountId: _selectedAccountId,
                  recalc: _recalculateBalance,
                )),
          child: const Text('开始增量迁移'),
        ),
      ],
    );
  }
}
