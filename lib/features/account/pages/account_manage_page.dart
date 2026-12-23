import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/money_utils.dart';
import '../../../shared/themes/app_theme.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/metric_card.dart';
import '../../../shared/widgets/page_container.dart';
import '../models/account_model.dart';
import '../providers/account_provider.dart';

class AccountManagePage extends StatefulWidget {
  const AccountManagePage({super.key});

  @override
  State<AccountManagePage> createState() => _AccountManagePageState();
}

class _AccountManagePageState extends State<AccountManagePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<AccountProvider>().load(),
    );
  }

  Future<void> _openEditor({AccountModel? existing}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AccountEditorDialog(existing: existing),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(existing == null ? '账户已创建' : '账户已更新')),
      );
    }
  }

  Future<void> _confirmDelete(AccountModel account) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('停用账户？'),
        content: Text(
          '“${account.displayName}”将被软删除，历史流水仍会保留，但不再计入当前资产汇总。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('停用'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final error = await context.read<AccountProvider>().delete(account);
    if (error != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AccountProvider>();
    final snapshot = provider.balanceSnapshot;
    final finance = AppTheme.financeColors(context);

    return Scaffold(
      appBar: AppBar(title: const Text('账户管理')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('新增账户'),
      ),
      body: provider.isLoading && provider.accounts.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : provider.error != null && provider.accounts.isEmpty
          ? EmptyState(
              icon: Icons.error_outline,
              title: '账户加载失败',
              subtitle: '${provider.error}',
              action: FilledButton(
                onPressed: provider.load,
                child: const Text('重试'),
              ),
            )
          : RefreshIndicator(
              onRefresh: provider.load,
              child: CenteredPageContent(
                maxWidth: 900,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: MetricCard(
                            label: '总资产',
                            value: formatAmount(snapshot.totalAssetsCents),
                            icon: Icons.account_balance_outlined,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: MetricCard(
                            label: '待还负债',
                            value: formatAmount(snapshot.totalLiabilitiesCents),
                            icon: Icons.credit_card_outlined,
                            iconColor: finance.expense,
                            valueColor: snapshot.totalLiabilitiesCents > 0
                                ? finance.expense
                                : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: MetricCard(
                            label: '净资产',
                            value: formatAmount(snapshot.netWorthCents),
                            icon: Icons.trending_up_outlined,
                            valueColor: snapshot.netWorthCents < 0
                                ? finance.expense
                                : Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (provider.accounts.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 48),
                        child: EmptyState(
                          icon: Icons.account_balance_wallet_outlined,
                          title: '还没有账户',
                          subtitle: '先添加一个活期账户（如招商银行工资卡），即可开始记账与转账。',
                        ),
                      )
                    else
                      for (final type in AccountTypes.all) ...[
                        _AccountGroupSection(
                          type: type,
                          accounts: provider.byType(type),
                          onEdit: (item) => _openEditor(existing: item),
                          onDelete: _confirmDelete,
                        ),
                      ],
                  ],
                ),
              ),
            ),
    );
  }
}

class _AccountGroupSection extends StatelessWidget {
  const _AccountGroupSection({
    required this.type,
    required this.accounts,
    required this.onEdit,
    required this.onDelete,
  });

  final String type;
  final List<AccountModel> accounts;
  final ValueChanged<AccountModel> onEdit;
  final ValueChanged<AccountModel> onDelete;

  IconData _iconForType() {
    switch (type) {
      case AccountTypes.cashChecking:
        return Icons.account_balance_wallet_outlined;
      case AccountTypes.fixedDeposit:
        return Icons.lock_clock_outlined;
      case AccountTypes.wealthProduct:
        return Icons.savings_outlined;
      case AccountTypes.liability:
        return Icons.credit_card_outlined;
      default:
        return Icons.account_balance_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (accounts.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);
    final total = accounts.fold<int>(0, (sum, item) => sum + item.balanceCents);
    final isLiability = type == AccountTypes.liability;
    final accent = isLiability ? finance.expense : theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  AccountTypes.label(type),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  formatAmount(total),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTheme.tabularFigures,
                    color: isLiability
                        ? finance.expense
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < accounts.length; i++) ...[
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
                      child: Icon(_iconForType(), color: accent, size: 20),
                    ),
                    title: Text(
                      accounts[i].displayName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      accounts[i].isWealthManaged
                          ? '由名下持有中/已到期未赎回持仓自动同步余额'
                          : (accounts[i].isLiability
                                ? '正数表示待还金额'
                                : (accounts[i].isLiquid ? '计入可用流动资金' : '非流动资产')),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          formatAmount(accounts[i].balanceCents),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontFeatures: AppTheme.tabularFigures,
                            color: isLiability ? finance.expense : null,
                          ),
                        ),
                        PopupMenuButton<String>(
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: 18,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          onSelected: (action) {
                            if (action == 'edit') onEdit(accounts[i]);
                            if (action == 'delete') onDelete(accounts[i]);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('编辑')),
                            PopupMenuItem(value: 'delete', child: Text('停用')),
                          ],
                        ),
                      ],
                    ),
                    onTap: () => onEdit(accounts[i]),
                  ),
                  if (i < accounts.length - 1) const Divider(indent: 68),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountEditorDialog extends StatefulWidget {
  const _AccountEditorDialog({this.existing});

  final AccountModel? existing;

  @override
  State<_AccountEditorDialog> createState() => _AccountEditorDialogState();
}

class _AccountEditorDialogState extends State<_AccountEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _bankController;
  late final TextEditingController _balanceController;
  late String _type;
  late bool _isLiquid;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final item = widget.existing;
    _nameController = TextEditingController(text: item?.name ?? '');
    _bankController = TextEditingController(text: item?.bankName ?? '');
    _balanceController = TextEditingController(
      text: item == null ? '0.00' : formatCentsPlain(item.balanceCents),
    );
    _type = item?.type ?? AccountTypes.cashChecking;
    _isLiquid = item?.isLiquid ?? AccountTypes.defaultIsLiquid(_type);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bankController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final balanceCents =
        parseAmountToCents(_balanceController.text, allowZero: true) ?? 0;
    final provider = context.read<AccountProvider>();

    String? error;
    if (_isEditing) {
      error = await provider.update(
        account: widget.existing!,
        name: _nameController.text,
        bankName: _bankController.text,
        isLiquid: _isLiquid,
        balanceCents: widget.existing!.isWealthManaged ? null : balanceCents,
      );
    } else {
      final result = await provider.create(
        name: _nameController.text,
        bankName: _bankController.text,
        type: _type,
        balanceCents: balanceCents,
        isLiquid: _isLiquid,
      );
      error = result.error;
    }

    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
    } else {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLiability = _type == AccountTypes.liability;
    final lockBalance = _isEditing && widget.existing!.isWealthManaged;

    return AlertDialog(
      title: Text(_isEditing ? '编辑账户' : '新增账户'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_isEditing)
                  DropdownButtonFormField<String>(
                    initialValue: _type,
                    decoration: const InputDecoration(labelText: '账户类型'),
                    items: [
                      for (final value in AccountTypes.all)
                        DropdownMenuItem(
                          value: value,
                          child: Text(AccountTypes.label(value)),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) {
                            if (value == null) return;
                            setState(() {
                              _type = value;
                              _isLiquid = AccountTypes.defaultIsLiquid(value);
                            });
                          },
                  ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameController,
                  enabled: !_saving,
                  autofocus: true,
                  maxLength: 30,
                  decoration: InputDecoration(
                    labelText: '账户名称',
                    hintText: isLiability ? '例如：招行信用卡' : '例如：工资卡',
                  ),
                  validator: (value) =>
                      (value == null || value.trim().isEmpty) ? '请输入账户名称' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _bankController,
                  enabled: !_saving,
                  maxLength: 30,
                  decoration: const InputDecoration(
                    labelText: '所属银行 / 机构（可选）',
                    hintText: '例如：招商银行',
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _balanceController,
                  enabled: !_saving && !lockBalance,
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
                  decoration: InputDecoration(
                    labelText: isLiability ? '当前待还金额' : '当前余额',
                    prefixText: '¥ ',
                    helperText: lockBalance
                        ? '定存/理财账户余额由名下持有中/已到期未赎回持仓自动同步维护'
                        : (isLiability ? '填写正数，净资产计算时自动扣减' : null),
                  ),
                  validator: (value) {
                    if (lockBalance) return null;
                    if (parseAmountToCents(value ?? '', allowZero: true) ==
                        null) {
                      return '请输入正确金额，最多两位小数';
                    }
                    return null;
                  },
                ),
                if (!isLiability) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('计入可用流动资金'),
                    value: _isLiquid,
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _isLiquid = value),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中…' : '保存'),
        ),
      ],
    );
  }
}
