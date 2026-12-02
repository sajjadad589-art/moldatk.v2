import 'package:flutter/material.dart';

import '../../../app/moldatk_theme.dart';
import '../../admin/presentation/admin_demo_screen.dart';
import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../../printing/presentation/sunmi_diagnostic_panel.dart';
import '../../settings/domain/tariff_amount_input.dart';
import '../domain/offline_demo_ledger.dart';

Future<void> editDemoRate(
  BuildContext context,
  OfflineDemoLedger ledger,
) async {
  var input = ledger.newInvoiceRate.toString();
  final form = GlobalKey<FormState>();
  final value = await showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('تسعيرة الفواتير الجديدة'),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: input,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'السعر بالدينار'),
              onChanged: (v) => input = v,
              validator: (v) {
                final n = parseTariffAmount(input);
                return n == null || n < 1 || n > 1000000
                    ? 'أدخل سعراً صحيحاً'
                    : null;
              },
            ),
            const Text('لا تتغير الفواتير الموجودة أو المبالغ المسددة.'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, parseTariffAmount(input));
            }
          },
          child: const Text('حفظ تجريبي'),
        ),
      ],
    ),
  );
  if (value != null) ledger.setNewInvoiceRate(value);
}

class OfflineDemoSettings extends StatelessWidget {
  const OfflineDemoSettings({
    required this.ledger,
    required this.onChanged,
    this.startInCashbox = false,
    super.key,
  });

  final OfflineDemoLedger ledger;
  final VoidCallback onChanged;
  final bool startInCashbox;

  Future<void> _editCabin(BuildContext context, DemoCabin? cabin) async {
    var name = cabin?.name ?? '';
    var capacity = cabin?.capacity.toString() ?? '';
    final form = GlobalKey<FormState>();
    final result = await showDialog<(String, int)>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(cabin == null ? 'إضافة كابينة' : 'تعديل الكابينة'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: name,
                  decoration: const InputDecoration(labelText: 'اسم الكابينة'),
                  onChanged: (v) => name = v,
                  validator: (v) => name.trim().isEmpty || name.length > 100
                      ? 'أدخل اسماً صحيحاً'
                      : null,
                ),
                TextFormField(
                  initialValue: capacity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'السعة بالأمبير',
                  ),
                  onChanged: (v) => capacity = v,
                  validator: (v) {
                    final n = parseTariffAmount(capacity);
                    final load = cabin == null ? 0 : ledger.cabinLoad(cabin.id);
                    return n == null || n < 1 || n > 10000 || n < load
                        ? 'السعة غير صالحة أو أقل من الحمل'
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
              if (form.currentState!.validate()) {
                Navigator.pop(context, (name, parseTariffAmount(capacity)!));
              }
            },
            child: const Text('حفظ تجريبي'),
          ),
        ],
      ),
    );
    if (!context.mounted || result == null) return;
    try {
      ledger.saveCabin(id: cabin?.id, name: result.$1, capacity: result.$2);
      onChanged();
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اسم مكرر أو سعة غير صالحة.')),
      );
    }
  }

  Future<void> _editTier(BuildContext context, String tier) async {
    var input = ledger.newInvoiceRates[tier]?.toString() ?? '';
    final form = GlobalKey<FormState>();
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('تسعيرة ${OfflineDemoLedger.tierLabels[tier]}'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: input,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'سعر الأمبير'),
            onChanged: (v) => input = v,
            validator: (_) {
              final n = parseTariffAmount(input);
              return n == null || n < 1 || n > 1000000
                  ? 'أدخل سعراً صحيحاً'
                  : null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(context, parseTariffAmount(input));
              }
            },
            child: const Text('حفظ للفواتير الجديدة'),
          ),
        ],
      ),
    );
    if (!context.mounted || value == null) return;
    try {
      ledger.setTierRate(tier, value);
      onChanged();
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر حفظ التسعيرة التجريبية.')),
      );
    }
  }

  Future<void> _previewNextMonth(BuildContext context) async {
    try {
      final p = ledger.previewNextMonth();
      final expected = ledger.savedOperations;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('معاينة الشهر ${p.month}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('عدد الفواتير: ${p.invoices}'),
                Text('المعفون: ${p.exempted}'),
                _moneyRow('استحقاق الشهر الجديد', p.charges),
                _moneyRow('خصومات الشهر الجديد', p.discounts),
                _moneyRow('الدين المرحل', p.carried),
                _moneyRow('إجمالي الدين المتوقع', p.outstanding),
                const Text('الاعتماد يصدر فواتير وهمية محلية دون قبض مبالغ.'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('اعتماد شهر تجريبي'),
            ),
          ],
        ),
      );
      if (!context.mounted || confirmed != true) return;
      ledger.activateNextMonth(p.month, expectedOperations: expected);
      onChanged();
    } on FormatException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('راجع أسعار الشهر والخصومات.')),
      );
    }
  }

  Future<void> _resetCashbox(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تصفير القاصة التجريبية'),
        content: Text(
          'سحب ${LegacyOwnerDashboard.money(ledger.cashBalance)} من القاصة. '
          'تبقى الفواتير والتقارير محفوظة محلياً، '
          'ويُمنع إلغاء الإيصالات السابقة للتصفير في هذه المحاكاة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد التصفير التجريبي'),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true || ledger.cashBalance <= 0) {
      return;
    }
    try {
      ledger.resetCashbox();
      onChanged();
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر حفظ تصفير القاصة محلياً.')),
      );
    }
  }

  Widget _moneyRow(String title, int amount) => ListTile(
    title: Text(title),
    trailing: Text(
      LegacyOwnerDashboard.money(amount),
      style: const TextStyle(fontWeight: FontWeight.bold),
    ),
  );

  static Widget _heading(String title) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(4, 12, 4, 4),
    child: Text(
      title,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
    ),
  );

  static Widget _icon(IconData icon, Color color) => Container(
    width: 38,
    height: 38,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, color: color, size: 19),
  );

  @override
  Widget build(BuildContext context) {
    final report = ledger.report;
    final years = ledger.invoiceYears;
    final months = ledger.invoiceMonths;
    final cashbox = Card(
      child: ExpansionTile(
        initiallyExpanded: startInCashbox,
        leading: _icon(Icons.account_balance_wallet_outlined, Colors.teal),
        title: const Text('الصندوق المالي'),
        subtitle: Text(LegacyOwnerDashboard.money(ledger.cashBalance)),
        children: [
          _moneyRow('رصيد القاصة', ledger.cashBalance),
          _moneyRow('إجمالي السحوبات', ledger.withdrawn),
          for (var i = 0; i < ledger.withdrawals.length; i++)
            _moneyRow('تصفير ${i + 1}', ledger.withdrawals[i]),
          OutlinedButton(
            onPressed: ledger.cashBalance > 0
                ? () => _resetCashbox(context)
                : null,
            child: const Text('تصفير الصندوق'),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (startInCashbox) cashbox,
        _heading('التقارير'),
        Card(
          child: ExpansionTile(
            leading: _icon(Icons.analytics_outlined, MoldatkTheme.blue),
            title: const Text('التقارير الشهرية'),
            subtitle: Text(report.month),
            children: [
              _moneyRow('المبلغ الكلي للشهر', report.charges),
              _moneyRow('إجمالي المسدد', report.paid),
              _moneyRow('إجمالي الديون', report.outstanding),
              _moneyRow('إجمالي الخصومات', ledger.totalDiscount),
              ListTile(
                title: const Text('المعفون'),
                trailing: Text('${report.freeCount}'),
              ),
              ListTile(
                title: const Text('عدد المشتركين'),
                trailing: Text('${report.subscribers}'),
              ),
              ListTile(
                title: const Text('المسددون / الجزئي / غير المسدد'),
                trailing: Text(
                  '${report.paidCount} / ${report.partialCount} / ${report.unpaidCount}',
                ),
              ),
            ],
          ),
        ),
        Card(
          child: ExpansionTile(
            leading: _icon(Icons.calendar_today_outlined, Colors.deepPurple),
            title: const Text('التقارير السنوية'),
            children: [
              const ListTile(
                subtitle: Text(
                  'حسب شهر إصدار الفاتورة، وليس تاريخ القبض النقدي.',
                ),
              ),
              for (final y in years.reversed) ...[
                ListTile(
                  title: Text('سنة ${y.period}'),
                  subtitle: Text('عدد الفواتير: ${y.count}'),
                ),
                _moneyRow('إجمالي الاستحقاق', y.charges),
                _moneyRow('المخصص للتسديد', y.paid),
                _moneyRow('الدين المتبقي', y.outstanding),
                for (final m in months.reversed)
                  if (m.period.startsWith(y.period))
                    ExpansionTile(
                      title: Text(m.period),
                      subtitle: Text(LegacyOwnerDashboard.money(m.outstanding)),
                      children: [
                        _moneyRow('استحقاق الفواتير', m.charges),
                        _moneyRow('المخصص للتسديد', m.paid),
                        _moneyRow('المتبقي', m.outstanding),
                      ],
                    ),
              ],
            ],
          ),
        ),
        if (!startInCashbox) cashbox,
        _heading('فروع وإعدادات المنظومة'),
        Card(
          child: ListTile(
            leading: _icon(Icons.price_change_outlined, Colors.teal),
            title: const Text('تسعيرة الفواتير الجديدة'),
            subtitle: Text(
              '${LegacyOwnerDashboard.money(ledger.newInvoiceRate)} للأمبير',
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () async {
              try {
                await editDemoRate(context, ledger);
                if (context.mounted) onChanged();
              } on FormatException {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تعذر حفظ التسعيرة محلياً.')),
                );
              }
            },
          ),
        ),
        Card(
          child: ListTile(
            leading: _icon(Icons.calendar_month_outlined, MoldatkTheme.blue),
            title: const Text('معاينة الشهر الجديد'),
            subtitle: const Text('معاينة ثم اعتماد محلي تجريبي'),
            onTap: () => _previewNextMonth(context),
          ),
        ),
        Card(
          child: ExpansionTile(
            leading: _icon(Icons.category_outlined, Colors.deepPurple),
            title: const Text('أنواع الاشتراكات'),
            children: [
              for (final tier in ['commercial', 'golden'])
                ListTile(
                  title: Text(OfflineDemoLedger.tierLabels[tier]!),
                  subtitle: Text(
                    ledger.newInvoiceRates[tier] == null
                        ? 'غير محدد'
                        : LegacyOwnerDashboard.money(
                            ledger.newInvoiceRates[tier],
                          ),
                  ),
                  trailing: IconButton(
                    tooltip: 'ضبط التسعيرة',
                    onPressed: () => _editTier(context, tier),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ),
              const ListTile(
                title: Text('مجاني'),
                subtitle: Text('من خلال الإعفاء التجريبي للمشترك'),
              ),
              const Text('التسعيرات الجديدة لا تعدل الفواتير السابقة.'),
            ],
          ),
        ),
        Card(
          child: ExpansionTile(
            leading: _icon(
              Icons.electrical_services_outlined,
              MoldatkTheme.cyan,
            ),
            title: const Text('إدارة الكابينات'),
            subtitle: Text('${ledger.cabins.length} كابينة'),
            children: [
              for (final c in ledger.cabins)
                ListTile(
                  title: Text(c.name),
                  subtitle: Text(
                    'الحمل: ${ledger.cabinLoad(c.id)} / ${c.capacity} أمبير',
                  ),
                  trailing: IconButton(
                    tooltip: 'تعديل الكابينة',
                    onPressed: () => _editCabin(context, c),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => _editCabin(context, null),
                icon: const Icon(Icons.add),
                label: const Text('إضافة كابينة'),
              ),
            ],
          ),
        ),
        Card(
          child: ListTile(
            leading: _icon(
              Icons.admin_panel_settings_outlined,
              Colors.deepPurple,
            ),
            title: const Text('معاينة إدارة المنصة'),
            subtitle: const Text('حسابات وصلاحيات تجريبية منفصلة'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AdminDemoScreen()),
            ),
          ),
        ),
        Card(
          child: ExpansionTile(
            leading: _icon(Icons.storage_outlined, MoldatkTheme.cyan),
            title: const Text('التخزين والمزامنة'),
            subtitle: const Text('محلي فقط — المزامنة معطلة'),
            children: [
              ListTile(
                title: const Text('العمليات المحلية المحفوظة'),
                trailing: Text('${ledger.savedOperations}'),
              ),
              const ListTile(
                title: Text('المزامنة مع السيرفر'),
                subtitle: Text('لا تُرسل البيانات الوهمية إلى أي سيرفر.'),
                trailing: Icon(Icons.cloud_off_outlined),
              ),
            ],
          ),
        ),
        Card(
          child: ExpansionTile(
            leading: _icon(Icons.print_outlined, MoldatkTheme.blue),
            title: const Text('الطباعة والإيصالات'),
            children: const [SunmiDiagnosticPanel()],
          ),
        ),
        const Text('البيانات التجريبية محفوظة على هذا الجهاز فقط.'),
      ],
    );
  }
}
