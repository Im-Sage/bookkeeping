import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:provider/provider.dart';

import '../../statistics/providers/statistics_provider.dart';
import '../../category/pages/category_manage_page.dart';
import '../../transaction/providers/transaction_provider.dart';
import '../repositories/backup_repository.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _backupRepository = BackupRepository();
  bool _isBusy = false;

  Future<void> _exportBackup() async {
    setState(() => _isBusy = true);
    try {
      final backup = await _backupRepository.createBackup();
      if (!mounted) return;
      final savedPath = await FlutterFileDialog.saveFile(
        params: SaveFileDialogParams(
          data: backup.bytes,
          fileName: backup.fileName,
          mimeTypesFilter: const ['application/json'],
        ),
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
      const jsonType = XTypeGroup(label: 'JSON', extensions: ['json']);
      final picked = await openFile(
        acceptedTypeGroups: const [jsonType],
        confirmButtonText: '导入',
      );
      if (picked == null || !mounted) return;
      final confirmed = await _confirm(
        title: '导入备份？',
        content: '导入备份会覆盖当前本地数据，是否继续？',
        confirmText: '覆盖并导入',
      );
      if (!confirmed || !mounted) return;
      setState(() => _isBusy = true);
      final bytes = await picked.readAsBytes();
      await _backupRepository.importBackupBytes(bytes);
      await _refreshData();
      if (mounted) _showMessage('备份导入成功');
    } on BackupFormatException catch (error) {
      if (mounted) _showMessage('导入失败：${error.message}', isError: true);
    } catch (error) {
      if (mounted) _showMessage('导入失败：$error', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _clearData() async {
    final confirmed = await _confirm(
      title: '清空所有记录？',
      content: '该操作将永久删除全部收支记录，且无法恢复。默认分类会保留。',
      confirmText: '确认清空',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _isBusy = true);
    try {
      await _backupRepository.clearTransactions();
      await _refreshData();
      if (mounted) _showMessage('所有收支记录已清空');
    } catch (error) {
      if (mounted) _showMessage('清空失败：$error', isError: true);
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
    bool destructive = false,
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
                style: destructive
                    ? FilledButton.styleFrom(backgroundColor: Colors.red)
                    : null,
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
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Text('数据备份', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          ListTile(
            enabled: !_isBusy,
            leading: const Icon(Icons.category_outlined),
            title: const Text('分类管理'),
            subtitle: const Text('新增、修改、排序或停用分类'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const CategoryManagePage()),
            ),
          ),
          ListTile(
            enabled: !_isBusy,
            leading: const Icon(Icons.upload_file_outlined),
            title: const Text('导出 JSON 备份'),
            subtitle: const Text('生成完整备份并选择保存位置'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _exportBackup,
          ),
          ListTile(
            enabled: !_isBusy,
            leading: const Icon(Icons.download_outlined),
            title: const Text('导入 JSON 备份'),
            subtitle: const Text('从备份文件覆盖恢复当前本地数据'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _importBackup,
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text('危险操作', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          ListTile(
            enabled: !_isBusy,
            leading: const Icon(
              Icons.delete_forever_outlined,
              color: Colors.red,
            ),
            title: const Text('清空所有收支记录', style: TextStyle(color: Colors.red)),
            subtitle: const Text('保留默认分类，删除操作不可恢复'),
            onTap: _clearData,
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              '建议在卸载应用、换手机或执行清空操作前先导出备份。',
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }
}
