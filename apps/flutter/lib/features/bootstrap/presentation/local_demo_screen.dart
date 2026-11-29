import 'package:flutter/material.dart';

import '../../payments/domain/payment_plan.dart';

/// Local, disposable sample ledger. No authentication, transport or storage.
class LocalDemoScreen extends StatefulWidget {
  const LocalDemoScreen({super.key});

  @override
  State<LocalDemoScreen> createState() => _LocalDemoScreenState();
}

class _LocalDemoScreenState extends State<LocalDemoScreen> {
  static const month = '2026-11';
  final _amount = TextEditingController();
  late List<PayableInvoice> _invoices = _seed();
  int _received = 0;
  PaymentPlan? _preview;
  String? _error;

  List<PayableInvoice> _seed() => const [
    PayableInvoice(
      id: 'sample-old',
      month: '2026-10',
      status: 'unpaid',
      total: 30000,
      paid: 0,
      remaining: 30000,
    ),
    PayableInvoice(
      id: 'sample-current',
      month: month,
      status: 'unpaid',
      total: 50000,
      paid: 0,
      remaining: 50000,
    ),
  ];

  int get _outstanding =>
      _invoices.fold(0, (sum, invoice) => sum + invoice.remaining);

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _calculate() {
    FocusScope.of(context).unfocus();
    setState(() {
      _preview = null;
      _error = null;
      try {
        _preview = PaymentPlan.calculate(
          activeMonth: month,
          amount: int.tryParse(_amount.text.trim()) ?? 0,
          recordedOutstanding: _outstanding,
          completeHistory: true,
          hasActiveTariff: true,
          invoices: _invoices,
        );
      } on FormatException {
        _error = 'أدخل مبلغاً موجباً لا يتجاوز المتبقي.';
      }
    });
  }

  void _apply() {
    final plan = _preview;
    if (plan == null) return;
    setState(() {
      final byId = {
        for (final allocation in plan.allocations)
          allocation.invoiceId: allocation,
      };
      _invoices = [
        for (final invoice in _invoices)
          if (byId[invoice.id] case final allocation?)
            PayableInvoice(
              id: invoice.id,
              month: invoice.month,
              status: allocation.statusAfter,
              total: invoice.total,
              paid: allocation.paidAfter,
              remaining: allocation.remainingAfter,
            )
          else
            invoice,
      ];
      _received += plan.received;
      _preview = null;
      _amount.clear();
    });
  }

  void _reset() {
    setState(() {
      _invoices = _seed();
      _received = 0;
      _preview = null;
      _error = null;
      _amount.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final preview = _preview;
    return Scaffold(
      appBar: AppBar(
        title: const Text('مولدتك — تجربة محلية'),
        actions: [
          IconButton(
            tooltip: 'إعادة بيانات المثال',
            onPressed: _reset,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: scheme.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'بيانات وهمية فقط. لا تسجيل دخول ولا اتصال بالسيرفر. '
                  'جميع التسديدات هنا محاكاة مؤقتة.',
                  style: TextStyle(color: scheme.onTertiaryContainer),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text('المشترك التجريبي 001'),
            Text('المتبقي: $_outstanding د.ع'),
            Text('المقبوض التجريبي: $_received د.ع'),
            const Divider(),
            for (final invoice in _invoices)
              ListTile(
                leading: const Icon(Icons.receipt_long),
                title: Text('فاتورة ${invoice.month}'),
                subtitle: Text(
                  'القيمة ${invoice.total} — المسدد ${invoice.paid}',
                ),
                trailing: Text('${invoice.remaining} د.ع'),
              ),
            const Divider(),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'مبلغ التحصيل التجريبي',
                errorText: _error,
              ),
              onChanged: (_) => setState(() {
                _preview = null;
                _error = null;
              }),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _outstanding == 0 ? null : _calculate,
              child: const Text('معاينة التسديد'),
            ),
            if (preview != null) ...[
              Text('للديون السابقة: ${preview.appliedToPrevious} د.ع'),
              Text('للشهر الحالي: ${preview.appliedToCurrent} د.ع'),
              Text('المتبقي بعد التسديد: ${preview.debtAfter} د.ع'),
              FilledButton.tonal(
                onPressed: _apply,
                child: const Text('تأكيد المحاكاة فقط'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
