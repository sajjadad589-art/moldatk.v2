import 'package:flutter/material.dart';

import '../../../app/moldatk_dialog.dart';
import '../../../app/moldatk_theme.dart';
import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../../settings/domain/tariff_amount_input.dart';
import '../domain/offline_demo_ledger.dart';

class OfflineDiscountDialog extends StatefulWidget {
  const OfflineDiscountDialog({
    required this.subscriber,
    required this.previewCharge,
    super.key,
  });

  final DemoSubscriber subscriber;
  final int Function(int halfAmperes) previewCharge;

  @override
  State<OfflineDiscountDialog> createState() => _OfflineDiscountDialogState();
}

class _OfflineDiscountDialogState extends State<OfflineDiscountDialog> {
  late final _input = TextEditingController(
    text: _format(widget.subscriber.discountHalfAmperes),
  );
  static final _amount = RegExp(r'^([0-9٠-٩۰-۹]*)(?:[.,٫]([05٠٥۰۵][0٠۰]*))?$');

  static String _format(int halves) =>
      '${halves ~/ 2}${halves.isOdd ? '.5' : ''}';

  static int? _parse(String text) {
    final value = text.trim();
    if (value.isEmpty) return null;
    final match = _amount.firstMatch(value);
    if (match == null) return null;
    final whole = match[1]!;
    final fractional = match[2];
    final units = parseTariffAmount(whole.isEmpty ? '0' : whole);
    if (units == null) return null;
    return units * 2 +
        (fractional != null && parseTariffAmount(fractional[0]) == 5 ? 1 : 0);
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  int? _charge(int? halves) {
    if (halves == null) return null;
    try {
      return widget.previewCharge(halves);
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final subscriber = widget.subscriber;
    final theme = Theme.of(context);
    final halfAmperes = _parse(_input.text);
    final charge = _charge(halfAmperes);
    final beforeDiscount = subscriber.grossCharge + subscriber.discount;
    final amountHint = subscriber.invoiceRate.isEven
        ? 'القيمة 0.5 تعني نصف أمبير'
        : 'التسعيرة الحالية تسمح بأمبيرات كاملة للخصم';
    final error = _input.text.trim().isEmpty || charge != null
        ? null
        : halfAmperes != null && halfAmperes >= subscriber.amperes * 2
        ? 'الخصم لازم يكون أقل من ${subscriber.amperes} أمبير'
        : subscriber.invoiceRate.isOdd
        ? 'أدخل عدد أمبيرات كاملاً'
        : 'أدخل أمبيرات كاملة أو أنصاف أمبير';

    return MoldatkDialog(
      icon: Icons.discount_outlined,
      title: const Text('خصم الأمبيرات الشهري'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            subscriber.name,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            'الاشتراك: ${subscriber.amperes} أمبير · ${LegacyOwnerDashboard.money(subscriber.invoiceRate)} للأمبير',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _input,
            textInputAction: TextInputAction.done,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'الأمبيرات المخصومة',
              prefixIcon: const Icon(Icons.bolt_outlined),
              helperText: amountHint,
              helperMaxLines: 2,
              errorText: error,
              errorMaxLines: 2,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (value, label) in [
                (1, 'نصف أمبير'),
                (2, 'أمبير واحد'),
                (0, 'بدون خصم'),
              ])
                if (_charge(value) != null)
                  ChoiceChip(
                    label: Text(label),
                    selected: value == halfAmperes,
                    onSelected: (_) => setState(() {
                      _input.text = _format(value);
                    }),
                  ),
            ],
          ),
          if (charge != null) ...[
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: MoldatkTheme.menuRadius,
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'الفاتورة الحالية: ${LegacyOwnerDashboard.money(subscriber.charge)}',
                    ),
                    Text(
                      'قيمة الخصم: ${LegacyOwnerDashboard.money(beforeDiscount - charge)}',
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'الفاتورة بعد الخصم: ${LegacyOwnerDashboard.money(charge)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed:
              charge == null || halfAmperes == subscriber.discountHalfAmperes
              ? null
              : () => Navigator.pop(context, halfAmperes),
          icon: const Icon(Icons.check_rounded),
          label: const Text('حفظ الخصم'),
        ),
      ],
    );
  }
}
