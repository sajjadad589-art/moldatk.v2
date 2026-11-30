import 'package:flutter/material.dart';

import '../../subscribers/domain/subscriber_detail.dart';
import '../domain/lump_settlement_plan.dart';
import '../domain/payment_plan.dart';

class LumpSettlementPreview extends StatefulWidget {
  const LumpSettlementPreview({required this.detail, super.key});

  final SubscriberDetail detail;

  @override
  State<LumpSettlementPreview> createState() => _LumpSettlementPreviewState();
}

class _LumpSettlementPreviewState extends State<LumpSettlementPreview> {
  final _amount = TextEditingController();
  LumpSettlementPlan? _plan;
  bool _invalid = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _calculate() {
    final detail = widget.detail;
    try {
      final result = LumpSettlementPlan.calculate(
        activeMonth: detail.activeMonth ?? '',
        amount: int.parse(_amount.text.trim()),
        recordedOutstanding: detail.amountDue,
        completeHistory: !detail.hasMore,
        hasActiveTariff: detail.activeMonth != null,
        invoices: [
          for (final invoice in detail.invoices)
            PayableInvoice(
              id: invoice.id,
              month: invoice.month,
              status: invoice.status,
              total: invoice.total,
              paid: invoice.paid,
              remaining: invoice.remaining,
            ),
        ],
      );
      setState(() {
        _plan = result;
        _invalid = false;
      });
    } catch (_) {
      setState(() {
        _plan = null;
        _invalid = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return AlertDialog(
      title: const Text('معاينة التسديد المقطوع'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('إجمالي الذمة: ${widget.detail.amountDue} د.ع'),
            const Text(
              'يُعفى فرق التسوية في المعاينة، والقاصة تحتسب المقبوض فقط.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'المبلغ المتفق على استلامه',
              ),
              onChanged: (_) => setState(() {
                _plan = null;
                _invalid = false;
              }),
            ),
            OutlinedButton(
              onPressed: _calculate,
              child: const Text('احتساب التسوية'),
            ),
            if (_invalid)
              const Text('المبلغ أو سجل الديون غير متطابق.'),
            if (plan != null) ...[
              const Divider(),
              Text('المقبوض المقترح: ${plan.received} د.ع'),
              Text('فرق التسوية: ${plan.waived} د.ع'),
              Text('المتبقي المقترح: ${plan.debtAfter} د.ع'),
              for (final row in plan.allocations)
                Text('${row.month}: قبض ${row.received}، إعفاء ${row.waived}'),
            ],
            const SizedBox(height: 12),
            const Text(
              'معاينة فقط — لا يتم قبض مبلغ أو تعديل دين أو فاتورة.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}
