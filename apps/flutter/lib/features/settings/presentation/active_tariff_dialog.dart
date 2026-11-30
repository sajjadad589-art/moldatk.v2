import 'package:flutter/material.dart';

import '../../auth/domain/operator_account.dart';
import '../../subscribers/domain/subscriber_draft.dart';
import '../domain/active_tariff_preview_request.dart';
import '../domain/tariff_amount_input.dart';
import '../domain/empty_active_tariff_command.dart';
import '../domain/unpaid_active_tariff_preview.dart';

class ActiveTariffDialog extends StatefulWidget {
  const ActiveTariffDialog({
    required this.account,
    required this.options,
    super.key,
  });

  final OperatorAccount account;
  final SubscriberDraftContext options;

  @override
  State<ActiveTariffDialog> createState() => _ActiveTariffDialogState();
}

class _ActiveTariffDialogState extends State<ActiveTariffDialog> {
  final _form = GlobalKey<FormState>();
  final _rate = <String, TextEditingController>{};
  final _fee = <String, TextEditingController>{};
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    for (final tier in widget.options.tiers) {
      final matches = widget.options.history.where(
        (item) =>
            item.tierId == tier.id &&
            item.tariff.monthId == widget.options.currentMonth,
      );
      final rate = matches.length == 1
          ? matches.single.tariff.pricePerAmpere.toString()
          : '';
      final fee = matches.length == 1
          ? matches.single.tariff.fixedFee.toString()
          : '';
      _rate[tier.id] = TextEditingController(
        text: tier.type == 'free' ? '0' : rate,
      );
      _fee[tier.id] = TextEditingController(
        text: tier.type == 'free' ? '0' : fee,
      );
    }
  }

  @override
  void dispose() {
    for (final controller in [..._rate.values, ..._fee.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _validate(String? value, {required bool positive}) {
    final n = parseTariffAmount(value);
    return n == null || n < (positive ? 1 : 0) || n > 999999999
        ? 'أدخل مبلغاً صحيحاً بالدينار'
        : null;
  }

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    try {
      final request = ActiveTariffPreviewRequest.prepare(
        account: widget.account,
        options: widget.options,
        prices: {
          for (final tier in widget.options.tiers)
            tier.id: {
              'pricePerAmpere': parseTariffAmount(_rate[tier.id]!.text)!,
              'fixedFee': parseTariffAmount(_fee[tier.id]!.text)!,
            },
        },
      );
      Navigator.pop(context, request);
    } catch (_) {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('معاينة تعديل التسعيرة النشطة'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('الشهر الحالي: ${widget.options.currentMonth}'),
              const Text('المعاينة لا تغير التسعيرة أو الفواتير أو الأرصدة.'),
              for (final tier in widget.options.tiers) ...[
                const Divider(),
                Text(tier.name, style: Theme.of(context).textTheme.titleMedium),
                TextFormField(
                  controller: _rate[tier.id],
                  readOnly: tier.type == 'free',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سعر الأمبير بالدينار',
                  ),
                  validator: (value) =>
                      _validate(value, positive: tier.type != 'free'),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _fee[tier.id],
                  readOnly: tier.type == 'free',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'الرسم الثابت بالدينار',
                  ),
                  validator: (value) => _validate(value, positive: false),
                ),
              ],
              if (_failed)
                const Text('تعذر مطابقة فئات التسعيرة. راجع الإعدادات.'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('رجوع'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('معاينة من السيرفر'),
        ),
      ],
    );
  }
}

class ActiveTariffPreviewDialog extends StatelessWidget {
  const ActiveTariffPreviewDialog({
    required this.preview,
    this.canSave = false,
    super.key,
  });

  final ActiveTariffPreview preview;
  final bool canSave;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('أثر تعديل التسعيرة'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('المشتركون: ${preview.subscribers}'),
            Text('فواتير الشهر: ${preview.currentInvoices}'),
            Text('حسابات الشهر: ${preview.currentAccounts}'),
            Text('المبالغ المدفوعة: ${preview.currentPaid} د.ع'),
            Text('المبالغ المتبقية: ${preview.currentOutstanding} د.ع'),
            const Divider(),
            if (preview.financialReviewRequired)
              const Text('توجد سجلات مالية تتطلب مراجعة قبل أي تعديل.'),
            const Text(
              'هذه معاينة للأرصدة الحالية وليست احتساباً للأرصدة الجديدة.',
            ),
            Text(
              canSave
                  ? 'الحفظ متاح للحساب الخالي فقط. يعيد السيرفر التحقق.'
                  : 'الحفظ معطل. لم تتغير أي تسعيرة أو فاتورة.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('إغلاق'),
        ),
        if (canSave && !preview.financialReviewRequired)
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد الحفظ'),
          ),
      ],
    );
  }
}

class EmptyActiveTariffConfirmation extends StatelessWidget {
  const EmptyActiveTariffConfirmation({required this.command, super.key});

  final EmptyActiveTariffCommand command;

  @override
  Widget build(BuildContext context) {
    final request = command.payload['previewCommand'] as Map;
    final prices = request['prices'] as Map;
    return AlertDialog(
      title: const Text('استعادة تعديل التسعيرة'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('الشهر: ${request['expectedActiveMonth']}'),
            for (final entry in prices.entries)
              Text(
                '${entry.key}: ${(entry.value as Map)['pricePerAmpere']} د.ع',
              ),
            if (command.isUnpaid) ...[
              Text('الفواتير: ${command.expectedTotals!['subscribers']}'),
              Text(
                'الدين الجديد: ${command.expectedTotals!['newOutstanding']} د.ع',
              ),
            ],
            const Text(
              'يعيد النظام الطلب الأصلي وقد ينفذه إذا لم ينفذ سابقاً.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('رجوع'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('استعادة'),
        ),
      ],
    );
  }
}

class UnpaidActiveTariffConfirmation extends StatelessWidget {
  const UnpaidActiveTariffConfirmation({required this.preview, super.key});

  final UnpaidActiveTariffPreview preview;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تأكيد إعادة احتساب التسعيرة'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('الفواتير: ${preview.subscribers}'),
            Text('الدين الحالي: ${preview.oldOutstanding} د.ع'),
            Text('الدين الجديد: ${preview.newOutstanding} د.ع'),
            const Text('لن تتغير الفواتير القديمة أو المبالغ المسددة.'),
            const Text('يعيد السيرفر فحص السجل قبل الحفظ.'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('رجوع'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('تأكيد إعادة الاحتساب'),
        ),
      ],
    );
  }
}
