import 'package:flutter/material.dart';

import '../../auth/domain/operator_account.dart';
import '../../subscribers/domain/subscriber_detail.dart';
import '../domain/payment_command.dart';

class PaymentPreview extends StatefulWidget {
  const PaymentPreview({
    required this.account,
    required this.detail,
    this.onCollect,
    this.enabled = true,
    super.key,
  });

  final OperatorAccount account;
  final SubscriberDetail detail;
  final Future<void> Function(PaymentCommand)? onCollect;
  final bool enabled;

  @override
  State<PaymentPreview> createState() => _PaymentPreviewState();
}

class _PaymentPreviewState extends State<PaymentPreview> {
  final _amount = TextEditingController();
  PaymentCommand? _preview;
  bool _invalid = false;
  bool _confirming = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _calculate({bool full = false}) {
    if (_confirming || !widget.enabled) return;
    try {
      final amount = full
          ? widget.detail.amountDue
          : int.parse(_amount.text.trim());
      final command = PaymentCommand.prepare(
        account: widget.account,
        detail: widget.detail,
        activeMonth: widget.detail.activeMonth!,
        hasActiveTariff: true,
        amount: amount,
      );
      if (full) _amount.text = amount.toString();
      setState(() {
        _preview = command;
        _invalid = false;
      });
    } catch (_) {
      setState(() {
        _preview = null;
        _invalid = true;
      });
    }
  }

  Future<void> _confirm() async {
    final command = _preview;
    final collect = widget.onCollect;
    if (command == null || collect == null || _confirming || !widget.enabled) {
      return;
    }
    setState(() => _confirming = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تأكيد تسديد الاختبار'),
          content: Text(
            '${widget.detail.subscriber.name}\n'
            'المبلغ: ${command.plan.received} د.ع\n'
            'المتبقي: ${command.plan.debtAfter} د.ع',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('تأكيد'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || !widget.enabled) return;
      // Invalidate the preview before dispatch; recovery handles uncertainty.
      setState(() => _preview = null);
      await collect(command);
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _preview?.plan;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'معاينة التسديد',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text('الشهر الفعال: ${widget.detail.activeMonth}'),
            TextField(
              controller: _amount,
              enabled: widget.enabled && !_confirming,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'المبلغ بالدينار'),
              onChanged: (_) => setState(() {
                _preview = null;
                _invalid = false;
              }),
            ),
            OutlinedButton(
              onPressed: widget.enabled && !_confirming ? _calculate : null,
              child: const Text('احتساب الدفعة'),
            ),
            OutlinedButton(
              onPressed: widget.enabled && !_confirming
                  ? () => _calculate(full: true)
                  : null,
              child: const Text('معاينة التسديد الكامل'),
            ),
            if (_invalid) const Text('المبلغ أو بيانات الفواتير غير متطابقة.'),
            if (plan != null) ...[
              const Divider(),
              Text('المبلغ: ${plan.received} د.ع'),
              Text('الدين السابق: ${plan.previousDebtBefore} د.ع'),
              Text('المخصص للديون: ${plan.appliedToPrevious} د.ع'),
              Text('المخصص للشهر الحالي: ${plan.appliedToCurrent} د.ع'),
              for (final allocation in plan.allocations)
                Text('${allocation.month}: ${allocation.amount} د.ع'),
              Text('المتبقي بعد التسديد: ${plan.debtAfter} د.ع'),
              const Text('معاينة فقط — لم يتم قبض أو حفظ أي مبلغ.'),
              if (widget.onCollect != null)
                FilledButton(
                  onPressed: widget.enabled && !_confirming ? _confirm : null,
                  child: const Text('تأكيد التسديد في الاختبار'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
