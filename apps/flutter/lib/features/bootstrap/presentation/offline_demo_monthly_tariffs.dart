import 'package:flutter/material.dart';

import '../../../app/moldatk_dialog.dart';
import '../../../app/moldatk_theme.dart';

import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../../settings/domain/tariff_amount_input.dart';
import '../domain/offline_demo_ledger.dart';
import 'offline_connection_button.dart';
import 'offline_demo_receipt.dart';

class OfflineDemoMonthlyTariffs extends StatefulWidget {
  const OfflineDemoMonthlyTariffs({
    required this.ledger,
    required this.onPreview,
    required this.onPreviewSavedRates,
    this.initialMonth,
    super.key,
  });

  final OfflineDemoLedger ledger;
  final ValueChanged<String> onPreview;
  final VoidCallback onPreviewSavedRates;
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

  void _prepareNextMonth() {
    final month = widget.ledger.nextMonth;
    try {
      widget.ledger.prepareMonthlyTariff(month);
      setState(() => _selected = month);
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تجهيز تسعيرة الشهر القادم.')),
      );
    }
  }

  void _openMonthRecords(String month) {
    final invoices = widget.ledger.invoicesForMonth(month).toList();
    final payments = [
      for (final receipt in widget.ledger.receipts.reversed)
        if (receipt.method == DemoPaymentMethod.free &&
            receipt.issuedMonth == month)
          (receipt, 0)
        else
          for (final allocation in receipt.allocations)
            if (allocation.month == month) (receipt, allocation.amount),
    ];
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: Text(_label(month)),
              actions: const [OfflineConnectionButton()],
              bottom: const TabBar(
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                indicatorColor: MoldatkTheme.gold,
                tabs: [
                  Tab(text: 'الفواتير'),
                  Tab(text: 'التسديدات'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: invoices.length,
                  itemBuilder: (context, index) {
                    final (subscriber, invoice) = invoices[index];
                    return Card(
                      child: ListTile(
                        title: Text(subscriber.name),
                        subtitle: Text(
                          'الفاتورة ${LegacyOwnerDashboard.money(invoice.total)}\n'
                          'المسدد ${LegacyOwnerDashboard.money(invoice.paid)} · '
                          'المتبقي ${LegacyOwnerDashboard.money(invoice.remaining)}',
                        ),
                      ),
                    );
                  },
                ),
                payments.isEmpty
                    ? const Center(
                        child: Text('ماكو وصولات مسجلة لفواتير هذا الشهر.'),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(14),
                        itemCount: payments.length,
                        itemBuilder: (context, index) {
                          final (receipt, amount) = payments[index];
                          return MoldatkChoiceTile(
                            title: receipt.subscriberName,
                            icon: Icons.receipt_long_outlined,
                            subtitle:
                                '${LegacyOwnerDashboard.money(amount)} لهذا الشهر'
                                ' · وصل ${receipt.id} · قبض ${receipt.issuedMonth}'
                                '${receipt.reversed ? ' · ملغى' : ''}',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => OfflineDemoReceipt(
                                  receipt: receipt,
                                  template: widget.ledger.receiptTemplate,
                                  generator: widget.ledger.generator,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _chooseMonth() async {
    var year = _selected.substring(0, 4);
    var month = int.parse(_selected.substring(5));
    final form = GlobalKey<FormState>();
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => MoldatkDialog(
        icon: Icons.calendar_month_outlined,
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
        icon: Icons.price_change_outlined,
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
    final months = ledger.billingMonths;
    final archived = ledger.isArchivedMonth(_selected);
    final invoices = ledger
        .invoicesForMonth(_selected)
        .map((row) => row.$2)
        .toList();
    final totals = invoices.isEmpty
        ? null
        : DemoInvoiceTotals.fromInvoices(_selected, invoices);
    final difference = _selected.compareTo(ledger.activeMonth);
    final saved = ledger.hasMonthlyTariff(_selected);
    final applied = ledger.isMonthlyTariffApplied(_selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (difference == 0 && ledger.hasUnappliedSavedRates)
          FilledButton(
            onPressed: widget.onPreviewSavedRates,
            child: const Text('تطبيق الأسعار المحفوظة على الشهر النشط'),
          ),
        if (ledger.nextMonth.length == 7)
          FilledButton.icon(
            onPressed: _prepareNextMonth,
            icon: const Icon(Icons.add),
            label: Text(
              ledger.hasMonthlyTariff(ledger.nextMonth)
                  ? 'فتح تسعيرة الشهر القادم'
                  : 'إضافة تسعيرة الشهر القادم',
            ),
          ),
        OutlinedButton.icon(
          onPressed: _chooseMonth,
          icon: const Icon(Icons.calendar_month_outlined),
          label: const Text('اختيار شهر التسعيرة'),
        ),
        if (months.isNotEmpty)
          Card(
            child: ExpansionTile(
              key: ValueKey(_selected),
              title: const Text('الأشهر المحفوظة'),
              children: [
                for (final month in months.reversed)
                  ListTile(
                    title: Text(_label(month)),
                    subtitle: Text(
                      month == ledger.activeMonth
                          ? 'الشهر النشط'
                          : ledger.isArchivedMonth(month)
                          ? 'مؤرشف'
                          : 'تسعيرة محفوظة',
                    ),
                    onTap: () => setState(() => _selected = month),
                    selected: _selected == month,
                  ),
              ],
            ),
          ),
        ListTile(
          title: Text(_label(_selected)),
          subtitle: Text(switch (difference) {
            < 0 => archived ? 'تسعيرة الشهر المؤرشف.' : 'تسعيرة مرجعية.',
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
        if (totals != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text('عرض فواتير وتسديدات الشهر'),
              subtitle: Text(
                'الاستحقاق ${LegacyOwnerDashboard.money(totals.charges)}\n'
                'المسدد ${LegacyOwnerDashboard.money(totals.paid)} · '
                'المتبقي ${LegacyOwnerDashboard.money(totals.outstanding)}',
              ),
              onTap: () => _openMonthRecords(_selected),
            ),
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
                  trailing: archived ? null : const Icon(Icons.edit_outlined),
                  onTap: archived
                      ? null
                      : () => _edit(tier.key, prices[tier.key]),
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
