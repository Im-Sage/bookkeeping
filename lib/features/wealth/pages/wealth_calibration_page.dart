import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/money_utils.dart';
import '../../../shared/themes/app_theme.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/page_container.dart';
import '../../account/providers/account_provider.dart';
import '../../transaction/providers/transaction_provider.dart';
import '../models/wealth_holding_model.dart';
import '../providers/wealth_provider.dart';

class WealthCalibrationPage extends StatefulWidget {
  const WealthCalibrationPage({super.key});

  @override
  State<WealthCalibrationPage> createState() => _WealthCalibrationPageState();
}

class _WealthCalibrationPageState extends State<WealthCalibrationPage> {
  final Map<String, TextEditingController> _controllers = {};
  bool _includeDeposits = false;
  bool _submitting = false;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(WealthHoldingModel holding) {
    return _controllers.putIfAbsent(
      holding.id,
      () => TextEditingController(
        text: formatCentsPlain(holding.currentValueCents),
      ),
    );
  }

  List<WealthHoldingModel> _targets(WealthProvider provider) => _includeDeposits
      ? provider.activeHoldings
      : provider.activeWealthProducts;

  int? _parsedCents(WealthHoldingModel holding) =>
      parseAmountToCents(_controllerFor(holding).text, allowZero: true);

  Future<void> _submit(List<WealthHoldingModel> targets) async {
    final drafts = <CalibrationDraftItem>[];
    for (final holding in targets) {
      final value = _parsedCents(holding);
      if (value == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('“${holding.productName}”输入金额无效')),
        );
        return;
      }
      drafts.add(
        CalibrationDraftItem(holdingId: holding.id, newValueCents: value),
      );
    }

    setState(() => _submitting = true);
    final wealthProvider = context.read<WealthProvider>();
    final accountProvider = context.read<AccountProvider>();
    final txProvider = context.read<TransactionProvider>();

    final outcome = await wealthProvider.calibrateBatch(drafts);
    if (!mounted) return;
    if (outcome.error != null) {
      setState(() => _submitting = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(outcome.error!)));
      return;
    }

    await Future.wait([accountProvider.load(), txProvider.loadAll()]);
    if (!mounted) return;
    final result = outcome.result!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '校准完成：已更新 ${result.calibratedCount} 项，'
          '生成盈亏调整流水 ${result.adjustedCount} 条（零差额项不产生流水）',
        ),
      ),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final finance = AppTheme.financeColors(context);
    final provider = context.watch<WealthProvider>();
    final targets = _targets(provider);

    var totalDeltaCents = 0;
    var changedCount = 0;
    for (final item in targets) {
      final parsed = _parsedCents(item);
      if (parsed != null) {
        final delta = parsed - item.currentValueCents;
        totalDeltaCents += delta;
        if (delta != 0) changedCount++;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('一键批量校准市值'),
        actions: [
          FilterChip(
            label: const Text('含定存'),
            selected: _includeDeposits,
            onSelected: _submitting
                ? null
                : (value) => setState(() => _includeDeposits = value),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: CenteredPageContent(
        maxWidth: 860,
        child: targets.isEmpty
            ? EmptyState(
                icon: Icons.tune_rounded,
                title: _includeDeposits ? '暂无持有中的存款/理财' : '暂无持有中的银行理财',
                subtitle: '请先添加净值/活期理财持仓后再进行批量校准。',
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Card(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Text(
                          '照搬银行 App 最新市值填入下方；差额不为 0 时自动生成 valuation_adjust 流水（不污染日常消费），'
                          '差额为 0 时仅更新上次校准时间。',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      itemCount: targets.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final holding = targets[index];
                        final controller = _controllerFor(holding);
                        final parsed = _parsedCents(holding);
                        final delta = parsed == null
                            ? null
                            : parsed - holding.currentValueCents;
                        final Color deltaColor = delta == null || delta == 0
                            ? Theme.of(context).colorScheme.onSurfaceVariant
                            : (delta > 0 ? finance.income : finance.expense);

                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        holding.productName,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    Chip(
                                      label: Text(
                                        WealthProductTypes.label(
                                          holding.productType,
                                        ),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${holding.accountDisplayName} · '
                                  '账面市值 ${formatAmount(holding.currentValueCents)} · '
                                  '上次校准 ${holding.lastCalibratedAt == null ? '未校准' : formatDateTime(holding.lastCalibratedAt!)}',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        fontFeatures: AppTheme.tabularFigures,
                                      ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: controller,
                                        enabled: !_submitting,
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                              decimal: true,
                                            ),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: AppTheme.tabularFigures,
                                        ),
                                        inputFormatters: [
                                          TextInputFormatter.withFunction((
                                            oldValue,
                                            newValue,
                                          ) {
                                            return RegExp(
                                                  r'^\d*\.?\d{0,2}$',
                                                ).hasMatch(newValue.text)
                                                ? newValue
                                                : oldValue;
                                          }),
                                        ],
                                        decoration: const InputDecoration(
                                          labelText: '最新市值（支持 0 清零）',
                                          prefixText: '¥ ',
                                          isDense: true,
                                        ),
                                        onChanged: (_) => setState(() {}),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    SizedBox(
                                      width: 120,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          const Text(
                                            '变动差额',
                                            style: TextStyle(fontSize: 11),
                                          ),
                                          Text(
                                            delta == null
                                                ? '格式无效'
                                                : (delta == 0
                                                      ? '¥0.00 (无流水)'
                                                      : formatAmount(
                                                          delta,
                                                          signed: true,
                                                        )),
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: deltaColor,
                                              fontFeatures:
                                                  AppTheme.tabularFigures,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  SafeArea(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerLow,
                        border: Border(
                          top: BorderSide(
                            color: Theme.of(
                              context,
                            ).colorScheme.outlineVariant.withValues(alpha: 0.4),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '合计盈亏：${formatAmount(totalDeltaCents, signed: true)}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: AppTheme.tabularFigures,
                                    color: totalDeltaCents == 0
                                        ? null
                                        : (totalDeltaCents > 0
                                              ? finance.income
                                              : finance.expense),
                                  ),
                                ),
                                Text(
                                  '共 ${targets.length} 项 · 将生成 $changedCount 条调整流水',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: _submitting
                                ? null
                                : () => _submit(targets),
                            icon: _submitting
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.check_rounded),
                            label: Text(_submitting ? '校准中…' : '确认批量校准'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
