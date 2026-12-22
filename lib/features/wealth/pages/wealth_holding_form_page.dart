import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/money_utils.dart';
import '../../account/models/account_model.dart';
import '../../account/pages/account_manage_page.dart';
import '../../account/providers/account_provider.dart';
import '../../transaction/providers/transaction_provider.dart';
import '../models/wealth_holding_model.dart';
import '../providers/wealth_provider.dart';

class WealthHoldingFormPage extends StatefulWidget {
  const WealthHoldingFormPage({
    super.key,
    this.existing,
    this.initialProductType,
  });

  final WealthHoldingModel? existing;
  final String? initialProductType;

  @override
  State<WealthHoldingFormPage> createState() => _WealthHoldingFormPageState();
}

class _WealthHoldingFormPageState extends State<WealthHoldingFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _principalController = TextEditingController();
  final _currentValueController = TextEditingController();
  final _rateController = TextEditingController();

  late String _productType;
  String? _accountId;
  String? _fundingAccountId;
  DateTime? _startDate;
  DateTime? _maturityDate;
  bool _saving = false;

  bool get _isEditing => widget.existing != null;
  bool get _isDeposit => WealthProductTypes.isDeposit(_productType);

  @override
  void initState() {
    super.initState();
    final item = widget.existing;
    _productType =
        item?.productType ??
        widget.initialProductType ??
        WealthProductTypes.fixedDeposit;
    _accountId = item?.accountId;
    _startDate = item?.startDate ?? (_isDeposit ? DateTime.now() : null);
    _maturityDate = item?.maturityDate;
    if (item != null) {
      _nameController.text = item.productName;
      _principalController.text = formatCentsPlain(item.principalCents);
      _currentValueController.text = formatCentsPlain(item.currentValueCents);
      if (item.annualRateBps != null) {
        _rateController.text =
            '${item.annualRateBps! ~/ 100}.${(item.annualRateBps! % 100).toString().padLeft(2, '0')}';
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDefaultAccount());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _principalController.dispose();
    _currentValueController.dispose();
    _rateController.dispose();
    super.dispose();
  }

  List<AccountModel> _eligibleAccounts(AccountProvider provider) {
    final targetType = _isDeposit
        ? AccountTypes.fixedDeposit
        : AccountTypes.wealthProduct;
    final exact = provider.byType(targetType);
    if (exact.isNotEmpty) return exact;
    return provider.accounts.where((a) => a.isWealthManaged).toList();
  }

  void _syncDefaultAccount() {
    final accountProvider = context.read<AccountProvider>();
    final eligible = _eligibleAccounts(accountProvider);
    setState(() {
      if (!eligible.any((a) => a.id == _accountId)) {
        _accountId = eligible.firstOrNull?.id;
      }
    });
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart
        ? (_startDate ?? DateTime.now())
        : (_maturityDate ??
              (_startDate ?? DateTime.now()).add(const Duration(days: 365)));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2015),
      lastDate: DateTime(2050),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_maturityDate != null && _maturityDate!.isBefore(picked)) {
          _maturityDate = picked;
        }
      } else {
        _maturityDate = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _accountId == null) return;
    if (_startDate != null &&
        _maturityDate != null &&
        _maturityDate!.isBefore(_startDate!)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('到期日不能早于起息日')));
      return;
    }

    final principalCents = parseAmountToCents(
      _principalController.text,
      allowZero: true,
    )!;
    final currentText = _currentValueController.text.trim();
    final currentValueCents = currentText.isEmpty
        ? principalCents
        : parseAmountToCents(currentText, allowZero: true)!;
    final rateText = _rateController.text.trim();
    final annualRateBps = rateText.isEmpty
        ? null
        : parsePercentToBps(rateText, allowZero: true);

    setState(() => _saving = true);
    final wealthProvider = context.read<WealthProvider>();
    final accountProvider = context.read<AccountProvider>();
    final txProvider = context.read<TransactionProvider>();
    final error = await wealthProvider.upsertHolding(
      holdingId: widget.existing?.id,
      accountId: _accountId!,
      productName: _nameController.text,
      productType: _productType,
      principalCents: principalCents,
      currentValueCents: currentValueCents,
      annualRateBps: annualRateBps,
      startDate: _startDate,
      maturityDate: _maturityDate,
      status: widget.existing?.status ?? WealthHoldingStatuses.active,
      fundingAccountId: _isEditing ? null : _fundingAccountId,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    await Future.wait([
      accountProvider.load(),
      if (!_isEditing && _fundingAccountId != null) txProvider.loadAll(),
    ]);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final accountProvider = context.watch<AccountProvider>();
    final eligible = _eligibleAccounts(accountProvider);
    final checking = accountProvider.checkingAccounts;

    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? '编辑持仓' : '新增存款 / 理财持仓')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              initialValue: _productType,
              decoration: const InputDecoration(labelText: '产品类型'),
              items: [
                for (final value in WealthProductTypes.all)
                  DropdownMenuItem(
                    value: value,
                    child: Text(WealthProductTypes.label(value)),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(() => _productType = value);
                      _syncDefaultAccount();
                    },
            ),
            const SizedBox(height: 12),
            if (eligible.isEmpty)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.account_balance_outlined),
                  title: const Text('还没有定期存款 / 银行理财账户'),
                  subtitle: const Text('请先创建一个对应类型的账户来归集持仓余额'),
                  trailing: TextButton(
                    onPressed: () async {
                      await Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => const AccountManagePage(),
                        ),
                      );
                      if (mounted) _syncDefaultAccount();
                    },
                    child: const Text('去创建'),
                  ),
                ),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: eligible.any((a) => a.id == _accountId)
                    ? _accountId
                    : null,
                decoration: const InputDecoration(
                  labelText: '所属账户',
                  helperText: '账户余额将自动等于名下所有 active 持仓市值之和',
                ),
                items: [
                  for (final account in eligible)
                    DropdownMenuItem(
                      value: account.id,
                      child: Text(
                        '${account.displayName} (${AccountTypes.label(account.type)})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _accountId = value),
              ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameController,
              enabled: !_saving,
              maxLength: 50,
              decoration: InputDecoration(
                labelText: '产品名称',
                hintText: _isDeposit ? '例如：招行三年大额存单 2026-01' : '例如：朝朝宝 / 某稳健月开',
              ),
              validator: (value) =>
                  (value == null || value.trim().isEmpty) ? '请输入产品名称' : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _principalController,
              enabled: !_saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [_decimalFormatter],
              decoration: const InputDecoration(
                labelText: '投入本金',
                prefixText: '¥ ',
              ),
              validator: (value) {
                if (parseAmountToCents(value ?? '', allowZero: true) == null) {
                  return '请输入有效金额，最多两位小数';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _currentValueController,
              enabled: !_saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [_decimalFormatter],
              decoration: const InputDecoration(
                labelText: '当前市值（留空则默认等于本金）',
                prefixText: '¥ ',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) return null;
                if (parseAmountToCents(value, allowZero: true) == null) {
                  return '请输入有效金额，最多两位小数';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _rateController,
              enabled: !_saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [_decimalFormatter],
              decoration: InputDecoration(
                labelText: _isDeposit ? '年化利率（用于按天预估应计利息）' : '参考年化利率（可选）',
                suffixText: '%',
                hintText: '例如：2.15',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) return null;
                if (parsePercentToBps(value, allowZero: true) == null) {
                  return '请输入正确年化百分比，最多两位小数';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_available_outlined),
              title: const Text('起息日'),
              subtitle: Text(
                _startDate == null ? '未设置' : formatDate(_startDate!),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_startDate != null)
                    IconButton(
                      onPressed: () => setState(() => _startDate = null),
                      icon: const Icon(Icons.clear),
                    ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              onTap: _saving ? null : () => _pickDate(isStart: true),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_busy_outlined),
              title: const Text('到期日（设置后自动纳入 7/30 天临期预警）'),
              subtitle: Text(
                _maturityDate == null ? '未设置' : formatDate(_maturityDate!),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_maturityDate != null)
                    IconButton(
                      onPressed: () => setState(() => _maturityDate = null),
                      icon: const Icon(Icons.clear),
                    ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              onTap: _saving ? null : () => _pickDate(isStart: false),
            ),
            if (!_isEditing && checking.isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: _fundingAccountId,
                decoration: const InputDecoration(
                  labelText: '扣款活期账户（可选）',
                  helperText: '选择后将自动生成一笔内部转账并扣减活期账户余额',
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('不扣款（录入已有存量持仓）'),
                  ),
                  for (final account in checking)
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
                    : (value) => setState(() => _fundingAccountId = value),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving || _accountId == null ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? '保存中…' : (_isEditing ? '保存修改' : '保存持仓')),
            ),
          ],
        ),
      ),
    );
  }
}

final _decimalFormatter = TextInputFormatter.withFunction((oldValue, newValue) {
  return RegExp(r'^\d*\.?\d{0,2}$').hasMatch(newValue.text)
      ? newValue
      : oldValue;
});
