import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../shared/themes/app_theme.dart';
import '../../../shared/utils/category_icons.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/page_container.dart';
import '../models/category_model.dart';
import '../providers/category_provider.dart';

class CategoryManagePage extends StatefulWidget {
  const CategoryManagePage({super.key});

  @override
  State<CategoryManagePage> createState() => _CategoryManagePageState();
}

class _CategoryManagePageState extends State<CategoryManagePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<CategoryProvider>().load(),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _edit({CategoryModel? item, required String type}) async {
    final result = await showDialog<({String name, String? icon})>(
      context: context,
      builder: (_) => _CategoryEditorDialog(item: item, type: type),
    );
    if (result == null || !mounted) return;
    final provider = context.read<CategoryProvider>();
    final error = item == null
        ? await provider.create(result.name, type, icon: result.icon)
        : await provider.rename(
            item,
            result.name,
            icon: result.icon,
            updateIcon: true,
          );
    if (error != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _delete(CategoryModel item) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除分类？'),
        content: Text('“${item.name}”将不再用于新记账，历史记录仍会保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      final error = await context.read<CategoryProvider>().delete(item);
      if (error != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error)));
      }
    }
  }

  Future<void> _move(String type, int from, int to) async {
    final error = await context.read<CategoryProvider>().move(type, from, to);
    if (error != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CategoryProvider>();
    final showLoader =
        provider.isLoading &&
        provider.expense.isEmpty &&
        provider.income.isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('分类管理'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: '支出'),
            Tab(text: '收入'),
          ],
        ),
      ),
      body: showLoader
          ? const Center(child: CircularProgressIndicator())
          : provider.error != null &&
                provider.expense.isEmpty &&
                provider.income.isEmpty
          ? EmptyState(
              icon: Icons.error_outline,
              title: '分类加载失败',
              subtitle: '${provider.error}',
              action: FilledButton(
                onPressed: provider.load,
                child: const Text('重试'),
              ),
            )
          : TabBarView(
              controller: _tabs,
              children: [_list(provider, 'expense'), _list(provider, 'income')],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(type: _tabs.index == 0 ? 'expense' : 'income'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('新增分类'),
      ),
    );
  }

  Widget _list(CategoryProvider provider, String type) {
    final items = provider.byType(type);
    if (items.isEmpty) {
      return const EmptyState(
        icon: Icons.category_outlined,
        title: '暂无分类',
        subtitle: '点击右下角“新增分类”创建。',
      );
    }
    final finance = AppTheme.financeColors(context);
    final accent = type == 'income' ? finance.income : finance.expense;

    return RefreshIndicator(
      onRefresh: provider.load,
      child: CenteredPageContent(
        maxWidth: 760,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var index = 0; index < items.length; index++) ...[
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          CategoryIcons.resolve(
                            iconKey: items[index].icon,
                            name: items[index].name,
                            type: type,
                          ),
                          color: accent,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        items[index].name,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      onTap: () => _edit(item: items[index], type: type),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: index == 0
                                ? null
                                : () => _move(type, index, index - 1),
                            icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                            tooltip: '上移',
                          ),
                          IconButton(
                            onPressed: index == items.length - 1
                                ? null
                                : () => _move(type, index, index + 1),
                            icon: const Icon(
                              Icons.arrow_downward_rounded,
                              size: 20,
                            ),
                            tooltip: '下移',
                          ),
                          IconButton(
                            onPressed: () => _delete(items[index]),
                            icon: const Icon(Icons.delete_outline_rounded, size: 20),
                            tooltip: '删除',
                          ),
                        ],
                      ),
                    ),
                    if (index < items.length - 1) const Divider(indent: 68),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryEditorDialog extends StatefulWidget {
  const _CategoryEditorDialog({required this.item, required this.type});

  final CategoryModel? item;
  final String type;

  @override
  State<_CategoryEditorDialog> createState() => _CategoryEditorDialogState();
}

class _CategoryEditorDialogState extends State<_CategoryEditorDialog> {
  late final TextEditingController _controller;
  String? _selectedIcon;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.item?.name ?? '');
    _selectedIcon = widget.item?.icon;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);
    final accent = widget.type == 'income' ? finance.income : finance.expense;
    final entries = CategoryIcons.selectableIcons.entries.toList();

    return AlertDialog(
      title: Text(widget.item == null ? '新增分类' : '修改分类'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _controller,
                autofocus: true,
                maxLength: 20,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: '分类名称',
                  prefixIcon: Icon(
                    CategoryIcons.resolve(
                      iconKey: _selectedIcon,
                      name: _controller.text,
                      type: widget.type,
                    ),
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '选择图标（不选则自动匹配）',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_selectedIcon != null)
                    TextButton(
                      onPressed: () => setState(() => _selectedIcon = null),
                      child: const Text('自动'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in entries)
                    InkWell(
                      onTap: () => setState(() => _selectedIcon = entry.key),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: _selectedIcon == entry.key
                              ? accent.withValues(alpha: 0.16)
                              : theme.colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(12),
                          border: _selectedIcon == entry.key
                              ? Border.all(color: accent, width: 1.8)
                              : null,
                        ),
                        child: Icon(
                          entry.value,
                          size: 20,
                          color: _selectedIcon == entry.key
                              ? accent
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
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
          onPressed: () {
            final value = _controller.text.trim();
            if (value.isNotEmpty) {
              Navigator.pop(context, (name: value, icon: _selectedIcon));
            }
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}
