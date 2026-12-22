import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/file_io_service.dart';
import '../../category/pages/category_manage_page.dart';
import '../../statistics/providers/statistics_provider.dart';
import '../../transaction/providers/transaction_provider.dart';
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

  Future<void> _exportBackup() async {
    setState(() => _isBusy = true);
    try {
      final backup = await _backupRepository.createBackup();
      if (!mounted) return;
      final savedPath = await _fileIo.saveFileBytes(
        fileName: backup.fileName,
        bytes: backup.bytes,
        mimeType: 'application/json',
      );
      if (mounted && savedPath != null) _showMessage('备份文件保存成功');
    } catch (error) {
      if (mounted) _showMessage('导出失败：$error', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _importBackup() async {
    try {
      final picked = await _fileIo.pickJsonFile();
      if (picked == null || !mounted) return;
      final confirmed = await _confirm(
        title: '导入旧版 JSON 备份？',
        content: 'Phase 2 接入 Supabase 后将采用增量合并迁移（默认不改写活期账户余额）。当前阶段仅校验文件格式。',
        confirmText: '校验文件',
      );
      if (!confirmed || !mounted) return;
      setState(() => _isBusy = true);
      await _backupRepository.importBackupBytes(picked.bytes);
      await _refreshData();
      if (mounted) _showMessage('备份导入成功');
    } on BackupFormatException catch (error) {
      if (mounted) _showMessage('备份格式错误：${error.message}', isError: true);
    } catch (error) {
      if (mounted) _showMessage('$error', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _signOut() async {
    final onSignOut = widget.onSignOut;
    if (onSignOut == null) return;
    final confirmed = await _confirm(
      title: '退出登录？',
      content: '退出后需重新输入邮箱与密码以访问云端资产数据。',
      confirmText: '退出登录',
    );
    if (!confirmed || !mounted) return;
    setState(() => _isBusy = true);
    try {
      await onSignOut();
    } catch (error) {
      if (mounted) _showMessage('退出失败：$error', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _refreshData() async {
    await Future.wait([
      context.read<TransactionProvider>().loadAll(),
      context.read<StatisticsProvider>().load(),
    ]);
  }

  Future<bool> _confirm({
    required String title,
    required String content,
    required String confirmText,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(content),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(confirmText),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置与备份')),
      body: ListView(
        children: [
          if (_isBusy) const LinearProgressIndicator(),
          if (widget.userEmail != null) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: Text(
                '云端账号',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(widget.userEmail!),
              subtitle: const Text('Supabase 实时同步已就绪（数据读写将在 Phase 2 接入）'),
            ),
            if (widget.onSignOut != null)
              ListTile(
                enabled: !_isBusy,
                leading: const Icon(Icons.logout_outlined),
                title: const Text('退出登录'),
                onTap: _signOut,
              ),
            const Divider(),
          ],
          if (widget.onThemeModeChanged != null) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('外观', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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
            const SizedBox(height: 8),
            const Divider(),
          ],
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text('数据与分类', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          ListTile(
            enabled: !_isBusy,
            leading: const Icon(Icons.category_outlined),
            title: const Text('分类管理'),
            subtitle: const Text('Phase 2 接入 Supabase 云端分类管理'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const CategoryManagePage()),
            ),
          ),
          ListTile(
            enabled: !_isBusy,
            leading: const Icon(Icons.upload_file_outlined),
            title: const Text('导出 JSON / CSV 备份'),
            subtitle: const Text('已统一使用全平台 file_selector（Phase 4 接入云端数据）'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _exportBackup,
          ),
          ListTile(
            enabled: !_isBusy,
            leading: const Icon(Icons.download_outlined),
            title: const Text('导入旧版 JSON 备份'),
            subtitle: const Text('使用 file_selector 选择并校验旧版备份文件'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _importBackup,
          ),
        ],
      ),
    );
  }
}
