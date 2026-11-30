import 'package:flutter/material.dart';

import '../../auth/domain/operator_account.dart';
import '../../subscribers/domain/subscriber_draft.dart';
import '../domain/month_activation_command.dart';
import '../domain/tariff_amount_input.dart';

class MonthTariffDialog extends StatefulWidget {
  const MonthTariffDialog({
    required this.account,
    required this.options,
    super.key,
  });

  final OperatorAccount account;
  final SubscriberDraftContext options;

  @override
  State<MonthTariffDialog> createState() => _MonthTariffDialogState();
}

class _MonthTariffDialogState extends State<MonthTariffDialog> {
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
      final request = MonthPreviewRequest.prepare(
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
      title: const Text('تسعيرة الشهر الجديد'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('الشهر الحالي: ${widget.options.currentMonth}'),
              const Text(
                'إدخال الأسعار لا يصدر فواتير. سيتم الاحتساب من السيرفر أولاً.',
              ),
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
          child: const Text('احتساب من السيرفر'),
        ),
      ],
    );
  }
}

class MonthBillingConfirmation extends StatelessWidget {
  const MonthBillingConfirmation({
    required this.preview,
    required this.canActivate,
    this.retry = false,
    super.key,
  });

  final MonthBillingPreview preview;
  final bool canActivate;
  final bool retry;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        retry ? 'استعادة اعتماد الشهر' : 'معاينة شهر ${preview.month}',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('الشهر: ${preview.month}'),
            Text('عدد الفواتير: ${preview.subscribers}'),
            Text('الإعفاءات: ${preview.exempted}'),
            Text('استحقاق الشهر: ${preview.charges} د.ع'),
            Text('الخصومات: ${preview.discounts} د.ع'),
            Text('الدين المرحل: ${preview.carried} د.ع'),
            const Divider(),
            Text(
              'إجمالي الدين المتوقع: ${preview.outstanding} د.ع',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              retry
                  ? 'إعادة الطلب الأصلي قد تنفذ الاعتماد إذا لم يتم سابقاً.'
                  : 'سيصدر الاعتماد فاتورة لكل مشترك دون قبض نقدي أو تعديل الفواتير السابقة.',
            ),
            if (preview.zeroCharge > 0)
              const Text('توجد فواتير صفرية تحتاج مراجعة.'),
            if (!canActivate)
              const Text(
                'المعاينة فقط متاحة. الاعتماد معطل أو الشهر لم يبدأ بعد.',
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('إغلاق'),
        ),
        if (canActivate)
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              retry ? 'استعادة الطلب الأصلي' : 'تأكيد إصدار الفواتير',
            ),
          ),
      ],
    );
  }
}
