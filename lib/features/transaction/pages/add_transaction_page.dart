import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/money_utils.dart';
import '../../../shared/themes/app_theme.dart';
import '../../../shared/utils/category_icons.dart';
import '../../../shared/widgets/page_container.dart';
import '../../../shared/widgets/responsive_shell.dart';
import '../../account/models/account_model.dart';
import '../../account/pages/account_manage_page.dart';
import '../../account/providers/account_provider.dart';
import '../../category/pages/category_manage_page.dart';
import '../../category/providers/category_provider.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';

class AddTransactionPage extends StatefulWidget {
  const AddTransactionPage({
    super.key,
    this.transaction,
    this.initialType,
    this.isDialog = false,
  });

  final TransactionModel? transaction;
  final String? initialType;
  final bool isDialog;

  /// Opens as a centered rounded dialog on wide screens and full-screen route
  /// on narrow mobile viewports.
  static Future<bool?> show(
    BuildContext context, {
    TransactionModel? transaction,
    String? initialType,
  }) {
    final isWide =
        MediaQuery.sizeOf(context).width >= ResponsiveShell.wideBreakpoint;
    if (isWide) {
      return showDialog<bool>(
        context: context,
        builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 760),
            child: AddTransactionPage(
              transaction: transaction,
              initialType: initialType,
              isDialog: true,
            ),
          ),
        ),
      );
    }
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddTransactionPage(
          transaction: transaction,
          initialType: initialType,
        ),
      ),
    );
  }

  @override
  State<AddTransactionPage> createState() => _AddTransactionPageState();
}

class _AddTransactionPageState extends State<AddTransactionPage> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  late String _type;
  String? _categoryId;
  String? _fromAccountId;
  String? _toAccountId;
  bool _saving = false;
  late DateTime _occurredAt;

  bool get _isEditing => widget.transaction != null;
  bool get _isTransfer => _type == TransactionTypes.transfer;

  @override
  void initState() {
    super.initState();
    final item = widget.transaction;
    _type = item?.type ?? widget.initialType ?? TransactionTypes.expense;
    _occurredAt = item?.occurredAt ?? DateTime.now();
    _categoryId = item?.categoryId;
    _fromAccountId = item?.fromAccountId;
    _toAccountId = item?.toAccountId;
    if (item != null) {
      _amountController.text = formatCentsPlain(item.amountCents);
      _noteController.text = item.note ?? '';
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrapData());
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _bootstrapData() async {
    final categoryProvider = context.read<CategoryProvider>();
    final accountProvider = context.read<AccountProvider>();
    await Future.wait([
      if (categoryProvider.expense.isEmpty && categoryProvider.income.isEmpty)
        categoryProvider.load(),
      if (accountProvider.accounts.isEmpty) accountProvider.load(),
    ]);
    if (!mounted) return;
    _syncDefaultSelections();
  }

  void _syncDefaultSelections() {
    final categories = context.read<CategoryProvider>().byType(_type);
    final accounts = context
        .read<AccountProvider>()
        .accounts
        .where((item) => !item.isWealthManaged)
        .toList();
    final checking = accounts
        .where((item) => item.type == AccountTypes.cashChecking)
        .toList();
    final defaultSource = (checking.isNotEmpty ? checking : accounts)
        .firstOrNull
        ?.id;

    setState(() {
      if (_isTransfer) {
        _categoryId = null;
        if (!accounts.any((item) => item.id == _fromAccountId)) {
          _fromAccountId = defaultSource;
        }
        if (!accounts.any((item) => item.id == _toAccountId) ||
            _toAccountId == _fromAccountId) {
          _toAccountId = accounts
              .where((item) => item.id != _fromAccountId)
              .firstOrNull
              ?.id;
        }
      } else {
        final keepExistingSoftDeleted =
            _isEditing &&
            widget.transaction?.type == _type &&
            widget.transaction?.categoryId == _categoryId &&
            _categoryId != null;
        if (!keepExistingSoftDeleted &&
            !categories.any((item) => item.id == _categoryId)) {
          _categoryId = categories.firstOrNull?.id;
        }
        if (_type == TransactionTypes.expense) {
          _toAccountId = null;
          if (!accounts.any((item) => item.id == _fromAccountId)) {
            _fromAccountId = defaultSource;
          }
        } else {
          _fromAccountId = null;
          if (!accounts.any((item) => item.id == _toAccountId)) {
            _toAccountId = defaultSource;
          }
        }
      }
    });
  }

  void _setQuickAmount(int yuan) {
    _amountController.text = yuan.toString();
    _amountController.selection = TextSelection.collapsed(
      offset: _amountController.text.length,
    );
    _formKey.currentState?.validate();
  }

  bool get _canSubmit {
    if (_saving || _isWealthLockedEdit) return false;
    if (_isTransfer) {
      return _fromAccountId != null &&
          _toAccountId != null &&
          _fromAccountId != _toAccountId;
    }
    if (_categoryId == null) return false;
    return _type == TransactionTypes.expense
        ? _fromAccountId != null
        : _toAccountId != null;
  }

  bool get _isWealthLockedEdit {
    if (!_isEditing) return false;
    final accountProvider = context.read<AccountProvider>();
    final fromAcc = accountProvider.findById(widget.transaction?.fromAccountId);
    final toAcc = accountProvider.findById(widget.transaction?.toAccountId);
    return (fromAcc?.isWealthManaged ?? false) ||
        (toAcc?.isWealthManaged ?? false);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || !_canSubmit) return;
    setState(() => _saving = true);
    final now = DateTime.now();
    final txProvider = context.read<TransactionProvider>();
    final accountProvider = context.read<AccountProvider>();

    final model = TransactionModel(
      id: widget.transaction?.id,
      type: _type,
      categoryId: _isTransfer ? null : _categoryId,
      fromAccountId: (_type == TransactionTypes.income) ? null : _fromAccountId,
      toAccountId: (_type == TransactionTypes.expense) ? null : _toAccountId,
      amountCents: parseAmountToCents(_amountController.text)!,
      note: _noteController.text,
      occurredAt: _occurredAt,
      createdAt: widget.transaction?.createdAt ?? now,
      updatedAt: now,
    );

    final saved = _isEditing
        ? await txProvider.updateTransaction(model)
        : await txProvider.addTransaction(model);
    if (!mounted) return;
    if (saved) {
      await accountProvider.load();
      if (mounted) Navigator.of(context).pop(true);
    } else {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败：${txProvider.error ?? '请重试'}')),
      );
    }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);
    final categoryProvider = context.watch<CategoryProvider>();
    final accountProvider = context.watch<AccountProvider>();
    final accounts = accountProvider.accounts
        .where((item) => !item.isWealthManaged)
        .toList();
    final fromAcc = accountProvider.findById(widget.transaction?.fromAccountId);
    final toAcc = accountProvider.findById(widget.transaction?.toAccountId);
    final isWealthLockedEdit =
        _isEditing &&
        ((fromAcc?.isWealthManaged ?? false) ||
            (toAcc?.isWealthManaged ?? false));
    final categories = _isTransfer
        ? const []
        : categoryProvider.byType(_type);
    final hasDeletedExistingCategory =
        !_isTransfer &&
        _isEditing &&
        widget.transaction?.type == _type &&
        widget.transaction?.categoryId == _categoryId &&
        _categoryId != null &&
        !categories.any((item) => item.id == _categoryId);

    final accentColor = _isTransfer
        ? finance.transfer
        : (_type == TransactionTypes.income ? finance.income : finance.expense);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: widget.isDialog
            ? theme.colorScheme.surfaceContainerLow
            : null,
        automaticallyImplyLeading: !widget.isDialog,
        title: Text(_isEditing ? '编辑记录' : '记一笔'),
        actions: [
          if (widget.isDialog)
            IconButton(
              tooltip: '关闭',
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: CenteredPageContent(
        maxWidth: 640,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: TransactionTypes.expense,
                    label: Text('支出'),
                    icon: Icon(Icons.remove_rounded),
                  ),
                  ButtonSegment(
                    value: TransactionTypes.income,
                    label: Text('收入'),
                    icon: Icon(Icons.add_rounded),
                  ),
                  ButtonSegment(
                    value: TransactionTypes.transfer,
                    label: Text('转账'),
                    icon: Icon(Icons.swap_horiz_rounded),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: _saving
                    ? null
                    : (value) {
                        setState(() => _type = value.first);
                        _syncDefaultSelections();
                      },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountController,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: accentColor,
                  fontFeatures: AppTheme.tabularFigures,
                ),
                inputFormatters: [
                  TextInputFormatter.withFunction((oldValue, newValue) {
                    return RegExp(r'^\d*\.?\d{0,2}$').hasMatch(newValue.text)
                        ? newValue
                        : oldValue;
                  }),
                ],
                decoration: InputDecoration(
                  labelText: '金额',
                  prefixText: '¥ ',
                  prefixStyle: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return '请输入金额';
                  final cents = parseAmountToCents(value);
                  if (cents == null) return '请输入大于 0 的金额，最多两位小数';
                  return null;
                },
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final amount in const [10, 20, 50, 100])
                    ActionChip(
                      label: Text(
                        '¥$amount',
                        style: const TextStyle(
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                      onPressed: _saving ? null : () => _setQuickAmount(amount),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (isWealthLockedEdit)
                Card(
                  color: theme.colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      '此流水涉及定存/理财账户（余额由持仓自动维护），不支持直接修改，请前往「理财」页执行赎回或批量校准。',
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                )
              else if (accounts.isEmpty)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('还没有可用的活期或负债账户'),
                    subtitle: const Text('定存/理财账户请在「理财」页操作买入、赎回或校准'),
                    trailing: TextButton(
                      onPressed: () async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => const AccountManagePage(),
                          ),
                        );
                        if (mounted) _syncDefaultSelections();
                      },
                      child: const Text('去创建'),
                    ),
                  ),
                )
              else ...[
                if (_type != TransactionTypes.income)
                  DropdownButtonFormField<String>(
                    initialValue: accounts.any((a) => a.id == _fromAccountId)
                        ? _fromAccountId
                        : null,
                    decoration: InputDecoration(
                      labelText: _isTransfer ? '转出账户' : '支出账户',
                      helperText: _isTransfer
                          ? '支持活期互转或还信用卡（转入负债）；买理财/定存请前往「理财」页'
                          : '选信用卡等负债账户时，待还金额会自动增加',
                    ),
                    items: [
                      for (final account in accounts)
                        DropdownMenuItem(
                          value: account.id,
                          child: Text(
                            '${account.displayName} (${formatAmount(account.balanceCents)})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _fromAccountId = value),
                  ),
                if (_isTransfer) const SizedBox(height: 12),
                if (_type != TransactionTypes.expense)
                  DropdownButtonFormField<String>(
                    initialValue: accounts.any((a) => a.id == _toAccountId)
                        ? _toAccountId
                        : null,
                    decoration: InputDecoration(
                      labelText: _isTransfer ? '转入账户' : '入账账户',
                      helperText: _isTransfer && _fromAccountId == _toAccountId
                          ? '转出与转入账户不能相同'
                          : null,
                    ),
                    items: [
                      for (final account in accounts)
                        DropdownMenuItem(
                          value: account.id,
                          child: Text(
                            '${account.displayName} (${formatAmount(account.balanceCents)})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _toAccountId = value),
                  ),
                if (_isTransfer &&
                    _fromAccountId != null &&
                    _fromAccountId == _toAccountId)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '请选择两个不同的账户进行转账',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                if (_isTransfer)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '内部转账不计入日常收支统计，也不改变总资产；还信用卡会同步减少活期与待还负债，净资产保持不变。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 10),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.schedule_rounded),
                  title: const Text('发生时间'),
                  subtitle: Text(
                    formatDateTime(_occurredAt),
                    style: const TextStyle(
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _saving ? null : _pickDateTime,
                ),
              ),
              if (!_isTransfer) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '选择分类',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => const CategoryManagePage(),
                          ),
                        );
                        if (mounted) _syncDefaultSelections();
                      },
                      icon: const Icon(Icons.settings_outlined, size: 16),
                      label: const Text('管理分类'),
                    ),
                  ],
                ),
                if (hasDeletedExistingCategory)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Chip(
                      avatar: const Icon(Icons.info_outline, size: 18),
                      label: Text(
                        '当前保留原已停用分类：${widget.transaction?.categoryName ?? '历史分类'}',
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                if (categoryProvider.isLoading && categories.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (categories.isEmpty && !hasDeletedExistingCategory)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: Text('暂无分类，请点击右上角“管理分类”创建')),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: categories.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          childAspectRatio: 1.35,
                        ),
                    itemBuilder: (context, index) {
                      final category = categories[index];
                      final selected = category.id == _categoryId;
                      return Material(
                        color: selected
                            ? accentColor.withValues(alpha: 0.14)
                            : theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: _saving
                              ? null
                              : () => setState(() => _categoryId = category.id),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: selected
                                  ? Border.all(color: accentColor, width: 1.8)
                                  : Border.all(
                                      color: theme.colorScheme.outlineVariant
                                          .withValues(alpha: 0.25),
                                    ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  CategoryIcons.resolve(
                                    iconKey: category.icon,
                                    name: category.name,
                                    type: category.type,
                                  ),
                                  size: 20,
                                  color: selected
                                      ? accentColor
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  category.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: selected
                                        ? accentColor
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
              const SizedBox(height: 16),
              TextFormField(
                controller: _noteController,
                maxLength: 100,
                decoration: const InputDecoration(labelText: '备注（可选）'),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _canSubmit ? _save : null,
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
      ),
    );
  }
}
