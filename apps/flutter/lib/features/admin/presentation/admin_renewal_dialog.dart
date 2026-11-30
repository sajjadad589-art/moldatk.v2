import 'package:flutter/material.dart';

import '../domain/admin_generator_summary.dart';
import '../domain/admin_renewal_preview.dart';
import '../domain/platform_admin_account.dart';

/// Uses synthetic plans in development only; no live renewal or charge.
class AdminRenewalDialog extends StatefulWidget {
  const AdminRenewalDialog({
    required this.account,
    required this.generator,
    super.key,
  });

  final PlatformAdminAccount account;
  final AdminGeneratorSummary generator;

  @override
  State<AdminRenewalDialog> createState() => _AdminRenewalDialogState();
}

class _AdminRenewalDialogState extends State<AdminRenewalDialog> {
  static const _plans = [
    AdminSubscriptionPlan(
      id: 'demo-monthly',
      name: 'شهري تجريبي',
      price: 30000,
      active: true,
      custom: false,
      days: 30,
    ),
    AdminSubscriptionPlan(
      id: 'demo-custom',
      name: 'مدة فحص تجريبية',
      price: 0,
      active: true,
      custom: true,
    ),
  ];
  var _plan = _plans.first;
  final _price = TextEditingController(text: '30000');
  final _minutes = TextEditingController(text: '30');
  final _method = TextEditingController(text: 'نقدي');
  final _notes = TextEditingController();
  AdminRenewalPreview? _preview;
  bool _error = false;

  @override
  void dispose() {
    _price.dispose();
    _minutes.dispose();
    _method.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _clear() => setState(() {
    _preview = null;
    _error = false;
  });

  void _calculate() {
    try {
      final preview = AdminRenewalPreview.prepare(
        account: widget.account,
        generatorId: widget.generator.id,
        plan: _plan,
        price: int.parse(_price.text.trim()),
        paymentMethod: _method.text,
        notes: _notes.text,
        customMinutes: _plan.custom ? int.parse(_minutes.text.trim()) : 0,
      );
      setState(() {
        _preview = preview;
        _error = false;
      });
    } catch (_) {
      setState(() {
        _preview = null;
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('معاينة تجديد الاشتراك'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.generator.name),
            const Text('الباقات والأسعار هنا افتراضية للاختبار فقط.'),
            for (final plan in _plans)
              ChoiceChip(
                label: Text(plan.name),
                selected: _plan == plan,
                onSelected: (_) => setState(() {
                  _plan = plan;
                  _price.text = plan.price.toString();
                  _preview = null;
                  _error = false;
                }),
              ),
            TextField(
              controller: _price,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'المبلغ المستحصل'),
              onChanged: (_) => _clear(),
            ),
            if (_plan.custom)
              TextField(
                controller: _minutes,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'مدة الفحص بالدقائق',
                ),
                onChanged: (_) => _clear(),
              ),
            TextField(
              controller: _method,
              decoration: const InputDecoration(labelText: 'طريقة الدفع'),
              onChanged: (_) => _clear(),
            ),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'ملاحظات'),
              onChanged: (_) => _clear(),
            ),
            OutlinedButton(
              onPressed: widget.account.canActivate ? _calculate : null,
              child: const Text('احتساب التجديد'),
            ),
            if (_error) const Text('المدة أو المبلغ أو الصلاحية غير صالحة.'),
            if (_preview case final result?) ...[
              Text('المدة: ${result.duration.inMinutes} دقيقة'),
              Text('المقبوض المقترح: ${result.body['price_iqd']} د.ع'),
              const Text('تاريخ الانتهاء النهائي يحدده الخادم عند التجديد.'),
            ],
            const Text('معاينة فقط — لا يتم تجديد الحساب أو تسجيل مبلغ.'),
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
