import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
    final controller = TextEditingController(text: item?.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(item == null ? '新增分类' : '修改分类'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 20,
          decoration: const InputDecoration(labelText: '分类名称'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.pop(context, value);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || !mounted) return;
    final provider = context.read<CategoryProvider>();
    final error = item == null
        ? await provider.create(name, type)
        : await provider.rename(item, name);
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
      await context.read<CategoryProvider>().delete(item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CategoryProvider>();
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
      body: provider.isLoading && provider.expense.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [_list(provider, 'expense'), _list(provider, 'income')],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(type: _tabs.index == 0 ? 'expense' : 'income'),
        icon: const Icon(Icons.add),
        label: const Text('新增分类'),
      ),
    );
  }

  Widget _list(CategoryProvider provider, String type) {
    final items = provider.byType(type);
    if (items.isEmpty) return const Center(child: Text('暂无分类，请点击下方按钮创建'));
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: items.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = items[index];
        return ListTile(
          title: Text(item.name),
          leading: CircleAvatar(child: Text('${index + 1}')),
          onTap: () => _edit(item: item, type: type),
          trailing: Wrap(
            children: [
              IconButton(
                onPressed: index == 0
                    ? null
                    : () => provider.move(type, index, index - 1),
                icon: const Icon(Icons.arrow_upward),
                tooltip: '上移',
              ),
              IconButton(
                onPressed: index == items.length - 1
                    ? null
                    : () => provider.move(type, index, index + 1),
                icon: const Icon(Icons.arrow_downward),
                tooltip: '下移',
              ),
              IconButton(
                onPressed: () => _delete(item),
                icon: const Icon(Icons.delete_outline),
                tooltip: '删除',
              ),
            ],
          ),
        );
      },
    );
  }
}
