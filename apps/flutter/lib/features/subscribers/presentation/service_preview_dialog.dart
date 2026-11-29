import 'package:flutter/material.dart';

import '../../auth/domain/operator_account.dart';
import '../domain/subscriber_detail.dart';
import '../domain/subscriber_draft.dart';
import '../domain/subscriber_service_preview.dart';
import '../domain/subscriber_service_command.dart';

class ServicePreviewDialog extends StatefulWidget {
  const ServicePreviewDialog({
    required this.account,
    required this.detail,
    required this.options,
    this.saveEnabled = false,
    super.key,
  });

  final OperatorAccount account;
  final SubscriberDetail detail;
  final SubscriberDraftContext options;
  final bool saveEnabled;

  @override
  State<ServicePreviewDialog> createState() => _ServicePreviewDialogState();
}

class _ServicePreviewDialogState extends State<ServicePreviewDialog> {
  late final _amps = TextEditingController(
    text: widget.detail.subscriber.amperes.toString(),
  );
  late final _discount = TextEditingController(
    text: ((widget.detail.discountHalfAmperes ?? 0) / 2).toString(),
  );
  String? _tier;
  SubscriberServicePreview? _preview;
  bool _failed = false;

  @override
  void dispose() {
    _amps.dispose();
    _discount.dispose();
    super.dispose();
  }

  void _invalidate() => setState(() {
    _preview = null;
    _failed = false;
  });

  void _calculate() {
    try {
      final discount = double.parse(_discount.text.trim());
      if (!discount.isFinite || discount < 0 || discount * 2 % 1 != 0) {
        throw const FormatException('Invalid discount');
      }
      final preview = SubscriberServicePreview.prepare(
        account: widget.account,
        detail: widget.detail,
        options: widget.options,
        tierId: _tier ?? '',
        amperes: int.parse(_amps.text.trim()),
        discountHalfAmperes: (discount * 2).toInt(),
      );
      setState(() {
        _preview = preview;
        _failed = false;
      });
    } catch (_) {
      setState(() {
        _preview = null;
        _failed = true;
      });
    }
  }

  SubscriberServiceCommand? _prepareSave(SubscriberServicePreview? preview) {
    if (!widget.saveEnabled || preview == null) return null;
    try {
      return SubscriberServiceCommand.prepare(
        account: widget.account,
        detail: widget.detail,
        options: widget.options,
        preview: preview,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    final command = _prepareSave(p);
    return AlertDialog(
      title: const Text('معاينة تعديل الاشتراك'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.detail.subscriber.name),
            Text(
              widget.saveEnabled
                  ? 'احتسب الدين ثم أكد الحفظ صراحةً.'
                  : 'احتساب فقط — لا يحفظ أي تعديل.',
            ),
            TextField(
              controller: _amps,
              decoration: const InputDecoration(labelText: 'الأمبيرات الجديدة'),
              keyboardType: TextInputType.number,
              onChanged: (_) => _invalidate(),
            ),
            TextField(
              controller: _discount,
              decoration: const InputDecoration(labelText: 'خصم الأمبيرات'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => _invalidate(),
            ),
            DropdownButtonFormField<String>(
              initialValue: _tier,
              decoration: const InputDecoration(labelText: 'الفئة الجديدة'),
              items: [
                for (final tier in widget.options.tiers)
                  DropdownMenuItem(value: tier.id, child: Text(tier.name)),
              ],
              onChanged: (value) {
                _tier = value;
                _invalidate();
              },
            ),
            if (_failed)
              const Text('تعذر الاحتساب. تحقق من السعة والتسعيرة وسجل الدين.'),
            if (p != null) ...[
              const Divider(),
              Text('الدين السابق: ${p.oldDebt} د.ع'),
              Text('الدين المتوقع: ${p.plan.totalOutstanding} د.ع'),
              Text('فاتورة الشهر: ${p.plan.newCurrentTotal} د.ع'),
              Text('المسدد المحفوظ: ${p.plan.currentPaid} د.ع'),
              Text(
                p.plan.reprice
                    ? 'إعادة احتساب الشهر الحالي فقط.'
                    : 'فاتورة الشهر محمية من التغيير.',
              ),
              if (widget.saveEnabled && command == null)
                const Text('هذه الحالة غير قابلة للحفظ الآمن حالياً.'),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إغلاق'),
        ),
        FilledButton(onPressed: _calculate, child: const Text('احتساب')),
        if (command != null)
          FilledButton(
            onPressed: () => Navigator.pop(context, command),
            child: const Text('تأكيد حفظ التعديل'),
          ),
      ],
    );
  }
}
