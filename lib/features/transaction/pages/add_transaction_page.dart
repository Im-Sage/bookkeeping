import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../category/models/category_model.dart';
import '../../category/repositories/category_repository.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../transaction_formatters.dart';

class AddTransactionPage extends StatefulWidget {
  const AddTransactionPage({super.key, this.transaction});
  final TransactionModel? transaction;

  @override
  State<AddTransactionPage> createState() => _AddTransactionPageState();
}

class _AddTransactionPageState extends State<AddTransactionPage> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final _categoryRepository = CategoryRepository();
  String _type = 'expense';
  List<CategoryModel> _categories = const [];
  int? _categoryId;
  bool _loadingCategories = true;
  bool _categoryLoadFailed = false;
  bool _saving = false;
  late DateTime _occurredAt;
  bool get _isEditing => widget.transaction != null;

  @override
  void initState() {
    super.initState();
    final item = widget.transaction;
    _type = item?.type ?? 'expense';
    _occurredAt = item?.occurredAt ?? DateTime.now();
    if (item != null) {
      _amountController.text =
          '${item.amountCents ~/ 100}.${(item.amountCents % 100).toString().padLeft(2, '0')}';
      _noteController.text = item.note ?? '';
    }
    _loadCategories();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    setState(() {
      _loadingCategories = true;
      _categoryLoadFailed = false;
      _categoryId = null;
    });
    try {
      final categories = await _categoryRepository.getByType(_type);
      if (!mounted) return;
      setState(() {
        _categories = categories;
        final existingId = widget.transaction?.type == _type
            ? widget.transaction?.categoryId
            : null;
        _categoryId = categories.any((item) => item.id == existingId)
            ? existingId
            : categories.firstOrNull?.id;
        _loadingCategories = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _categories = const [];
        _loadingCategories = false;
        _categoryLoadFailed = true;
      });
    }
  }

  void _setQuickAmount(int yuan) {
    _amountController.text = yuan.toString();
    _amountController.selection = TextSelection.collapsed(
      offset: _amountController.text.length,
    );
    _formKey.currentState?.validate();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _categoryId == null) return;
    setState(() => _saving = true);
    final now = DateTime.now();
    try {
      final transaction = TransactionModel(
        id: widget.transaction?.id,
        type: _type,
        categoryId: _categoryId!,
        amountCents: parseAmountToCents(_amountController.text)!,
        note: _noteController.text,
        occurredAt: _occurredAt,
        createdAt: widget.transaction?.createdAt ?? now,
        updatedAt: now,
      );
      final provider = context.read<TransactionProvider>();
      final saved = _isEditing
          ? await provider.updateTransaction(transaction)
          : await provider.addTransaction(transaction);
      if (!mounted) return;
      if (saved) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _saving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('保存失败，请重试')));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('保存失败，请重试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? '编辑记录' : '记一笔')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'expense',
                  label: Text('支出'),
                  icon: Icon(Icons.remove),
                ),
                ButtonSegment(
                  value: 'income',
                  label: Text('收入'),
                  icon: Icon(Icons.add),
                ),
              ],
              selected: {_type},
              onSelectionChanged: _saving
                  ? null
                  : (value) {
                      setState(() => _type = value.first);
                      _loadCategories();
                    },
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _amountController,
              autofocus: true,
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
                labelText: '金额',
                prefixText: '¥ ',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) return '请输入金额';
                final cents = parseAmountToCents(value);
                if (cents == null) return '请输入正确金额，最多两位小数';
                if (cents <= 0) return '金额必须大于 0';
                return null;
              },
              textInputAction: TextInputAction.next,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: const Text('发生时间'),
              subtitle: Text(formatDateTime(_occurredAt)),
              trailing: const Icon(Icons.chevron_right),
              onTap: _saving ? null : _pickDateTime,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final amount in const [10, 20, 50, 100])
                  ActionChip(
                    label: Text('¥$amount'),
                    onPressed: _saving ? null : () => _setQuickAmount(amount),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('选择分类', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            if (_loadingCategories)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_categoryLoadFailed)
              Center(
                child: TextButton.icon(
                  onPressed: _loadCategories,
                  icon: const Icon(Icons.refresh),
                  label: const Text('分类加载失败，点击重试'),
                ),
              )
            else if (_categories.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text('暂无分类，请先到设置中创建分类')),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _categories.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 1.8,
                ),
                itemBuilder: (context, index) {
                  final category = _categories[index];
                  final selected = category.id == _categoryId;
                  return Material(
                    color: selected
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: _saving
                          ? null
                          : () => setState(() => _categoryId = category.id),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: selected
                              ? Border.all(
                                  color: Theme.of(context).colorScheme.primary,
                                  width: 2,
                                )
                              : null,
                        ),
                        child: Text(
                          category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: selected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: selected
                                ? Theme.of(context).colorScheme.primary
                                : null,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _noteController,
              maxLength: 100,
              decoration: const InputDecoration(labelText: '备注（可选）'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _saving || _loadingCategories || _categoryId == null
                  ? null
                  : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? '保存中…' : (_isEditing ? '保存修改' : '保存')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_occurredAt),
    );
    if (time == null || !mounted) return;
    setState(
      () => _occurredAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }
}
