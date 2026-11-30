import 'package:flutter/material.dart';

import '../../auth/domain/operator_account.dart';
import '../../subscribers/domain/subscriber_draft.dart';
import '../domain/initial_tariff_command.dart';
import '../domain/tariff_amount_input.dart';

class InitialTariffDialog extends StatefulWidget {
  const InitialTariffDialog({
    required this.account,
    required this.options,
    super.key,
  });

  final OperatorAccount account;
  final SubscriberDraftContext options;

  @override
  State<InitialTariffDialog> createState() => _InitialTariffDialogState();
}

class _InitialTariffDialogState extends State<InitialTariffDialog> {
  final _form = GlobalKey<FormState>();
  final _prices = {
    for (final type in InitialTariffCommand.paidTypes)
      type: TextEditingController(),
  };
  bool _failed = false;

  @override
  void dispose() {
    for (final c in _prices.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _preview() {
    if (!(_form.currentState?.validate() ?? false)) return;
    try {
      final command = InitialTariffCommand.prepare(
        account: widget.account,
        options: widget.options,
        prices: {
          for (final e in _prices.entries)
            e.key: parseTariffAmount(e.value.text)!,
        },
        now: DateTime.now(),
      );
      Navigator.pop(context, command);
    } catch (_) {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إنشاء التسعيرة الأولى'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('للمولدة الجديدة فقط. لا ينشئ فواتير أو ديوناً.'),
              for (final type in InitialTariffCommand.paidTypes)
                TextFormField(
                  controller: _prices[type],
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        '${InitialTariffCommand.labels[type]} — سعر الأمبير',
                  ),
                  validator: (value) {
                    final n = parseTariffAmount(value);
                    return n == null || n < 1 || n > 999999999
                        ? 'أدخل سعراً صحيحاً بالدينار'
                        : null;
                  },
                ),
              const Text('المجاني: 0 د.ع — الرسم الثابت: 0 د.ع'),
              if (_failed) const Text('تعذر تجهيز التسعيرة الأولى.'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('رجوع'),
        ),
        FilledButton(onPressed: _preview, child: const Text('معاينة')),
      ],
    );
  }
}

class InitialTariffConfirmation extends StatelessWidget {
  const InitialTariffConfirmation({
    required this.command,
    required this.retry,
    super.key,
  });

  final InitialTariffCommand command;
  final bool retry;

  @override
  Widget build(BuildContext context) {
    final prices = command.payload['prices'] as Map;
    return AlertDialog(
      title: Text(retry ? 'استعادة التسعيرة الأولى' : 'تأكيد التسعيرة الأولى'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('الشهر: ${command.payload['month']}'),
            for (final type in InitialTariffCommand.paidTypes)
              Text('${InitialTariffCommand.labels[type]}: ${prices[type]} د.ع'),
            const Text('المجاني: 0 د.ع'),
            const Text(
              'يتحقق السيرفر من خلو الحساب من المشتركين والسجل المالي.',
            ),
            if (retry)
              const Text('قد ينفذ الطلب الأصلي الآن إذا لم ينفذ سابقاً.'),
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
          child: Text(retry ? 'استعادة الطلب الأصلي' : 'تأكيد الحفظ'),
        ),
      ],
    );
  }
}
