import 'package:flutter/material.dart';

import '../../../app/moldatk_dialog.dart';
import '../../../app/moldatk_theme.dart';

import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../../settings/domain/tariff_amount_input.dart';
import '../domain/offline_demo_ledger.dart';

class OfflineDemoMonthlyTariffs extends StatefulWidget {
  const OfflineDemoMonthlyTariffs({
    required this.ledger,
    required this.onPreview,
    this.initialMonth,
    super.key,
  });

  final OfflineDemoLedger ledger;
  final ValueChanged<String> onPreview;
  final String? initialMonth;

  @override
  State<OfflineDemoMonthlyTariffs> createState() =>
      _OfflineDemoMonthlyTariffsState();
}

class _OfflineDemoMonthlyTariffsState extends State<OfflineDemoMonthlyTariffs> {
  static const _months = [
    'كانون الثاني',
    'شباط',
    'آذار',
    'نيسان',
    'أيار',
    'حزيران',
    'تموز',
    'آب',
    'أيلول',
    'تشرين الأول',
    'تشرين الثاني',
    'كانون الأول',
  ];
  late var _selected =
      widget.initialMonth ??
      (widget.ledger.nextMonth.length == 7
          ? widget.ledger.nextMonth
          : widget.ledger.activeMonth);

  String _label(String month) =>
      '${_months[int.parse(month.substring(5)) - 1]} ${month.substring(0, 4)}';

  Future<void> _chooseMonth() async {
    var year = _selected.substring(0, 4);
    var month = int.parse(_selected.substring(5));
    final form = GlobalKey<FormState>();
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => MoldatkDialog(
        title: const Text('اختيار شهر التسعيرة'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  borderRadius: MoldatkTheme.menuRadius,
                  initialValue: month,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الشهر'),
                  items: [
                    for (var i = 0; i < _months.length; i++)
                      DropdownMenuItem(
                        value: i + 1,
                        child: Text(
                          '${_months[i]} (${(i + 1).toString().padLeft(2, '0')})',
                        ),
                      ),
                  ],
                  onChanged: (value) => month = value ?? month,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: year,
                  decoration: const InputDecoration(labelText: 'السنة'),
                  keyboardType: TextInputType.number,
                  onChanged: (value) => year = value,
                  validator: (value) {
                    final number = parseTariffAmount(value);
                    return number == null || number < 1 || number > 9999
                        ? 'أدخل سنة صحيحة'
                        : null;
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              final y = parseTariffAmount(year).toString().padLeft(4, '0');
              final m = month.toString().padLeft(2, '0');
              Navigator.pop(context, '$y-$m');
            },
            child: const Text('اختيار الشهر'),
          ),
        ],
      ),
    );
    if (mounted && selected != null) setState(() => _selected = selected);
  }

  Future<void> _edit(String tier, DemoTariff? tariff) async {
    final month = _selected;
    var rate = tariff?.rate.toString() ?? '';
    var fee = tariff?.fixedFee.toString() ?? '0';
    final form = GlobalKey<FormState>();
    final selected = await showDialog<DemoTariff>(
      context: context,
      builder: (context) => MoldatkDialog(
        title: Text('${widget.ledger.tierLabels[tier]} · ${_label(month)}'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: rate,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سعر الأمبير بالدينار',
                  ),
                  onChanged: (value) => rate = value,
                  validator: (value) {
                    final number = parseTariffAmount(value);
                    return number == null || number < 1 || number > 1000000
                        ? 'أدخل سعر أمبير صحيحاً'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: fee,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'الرسم الثابت على الفاتورة',
                  ),
                  onChanged: (value) => fee = value,
                  validator: (value) {
                    final number = parseTariffAmount(value);
                    return number == null || number > 1000000
                        ? 'أدخل رسماً صحيحاً أو صفراً'
                        : null;
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              Navigator.pop(context, (
                rate: parseTariffAmount(rate)!,
                fixedFee: parseTariffAmount(fee)!,
              ));
            },
            child: const Text('حفظ تسعيرة الشهر'),
          ),
        ],
      ),
    );
    if (!mounted || selected == null) return;
    try {
      setState(
        () => widget.ledger.saveMonthlyTariff(
          month,
          tier,
          rate: selected.rate,
          fixedFee: selected.fixedFee,
        ),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ تسعيرة ${_label(month)}.')),
      );
    } on FormatException {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر حفظ تسعيرة الشهر.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = widget.ledger;
    final prices = ledger.tariffsFor(_selected);
    final months = ledger.tariffMonths;
    final difference = _selected.compareTo(ledger.activeMonth);
    final saved = ledger.hasMonthlyTariff(_selected);
    final applied = ledger.isMonthlyTariffApplied(_selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: _chooseMonth,
          icon: const Icon(Icons.calendar_month_outlined),
          label: const Text('اختيار شهر التسعيرة'),
        ),
        if (months.isNotEmpty)
          Card(
            child: ExpansionTile(
              title: const Text('الأشهر المحفوظة'),
              children: [
                for (final month in months.reversed)
                  ListTile(
                    title: Text(_label(month)),
                    onTap: () => setState(() => _selected = month),
                    selected: _selected == month,
                  ),
              ],
            ),
          ),
        ListTile(
          title: Text(_label(_selected)),
          subtitle: Text(switch (difference) {
            < 0 => 'تسعيرة مرجعية. مبالغ الفواتير الصادرة تبقى محفوظة.',
            0 =>
              applied
                  ? 'التسعيرة معتمدة للشهر النشط.'
                  : 'عاين أثر التسعيرة على المبلغ الكلي قبل اعتمادها.',
            _ =>
              saved
                  ? 'تسعيرة محفوظة بانتظار الاعتماد.'
                  : 'أسعار افتراضية. احفظ تسعيرة هذا الشهر قبل اعتماده.',
          }),
        ),
        if (difference >= 0 && saved && !applied)
          OutlinedButton(
            onPressed: () => widget.onPreview(_selected),
            child: Text(
              difference == 0
                  ? 'معاينة اعتماد تسعيرة الشهر النشط'
                  : 'معاينة فواتير الشهر المختار',
            ),
          ),
        Card(
          child: Column(
            children: [
              for (final tier in ledger.tierLabels.entries)
                ListTile(
                  title: Text(tier.value),
                  subtitle: Text(_amount(prices[tier.key])),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _edit(tier.key, prices[tier.key]),
                ),
            ],
          ),
        ),
      ],
    );
  }

  String _amount(DemoTariff? tariff) => tariff == null
      ? 'السعر غير محدد'
      : '${LegacyOwnerDashboard.money(tariff.rate)} للأمبير'
            ' · رسم ثابت ${LegacyOwnerDashboard.money(tariff.fixedFee)}';
}
