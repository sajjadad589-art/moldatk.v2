import 'package:flutter/material.dart';

import '../../../app/moldatk_dialog.dart';

import '../../../app/moldatk_theme.dart';
import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../../printing/presentation/sunmi_diagnostic_panel.dart';
import '../../settings/domain/tariff_amount_input.dart';
import '../domain/offline_demo_ledger.dart';
import 'offline_demo_collectors.dart';
import 'offline_demo_monthly_tariffs.dart';
import 'offline_demo_settings_details.dart';

enum _SettingsSection {
  reports('التقارير', Icons.analytics_outlined, MoldatkTheme.blue),
  tariffs(
    'تسعيرة الأمبير والاشتراكات',
    Icons.price_change_outlined,
    Colors.teal,
  ),
  monthlyTariffs(
    'تسعيرة الأجور الشهرية',
    Icons.calendar_month_outlined,
    Colors.teal,
  ),
  cashbox('الصندوق المالي', Icons.account_balance_wallet_outlined, Colors.teal),
  activity('سجل الحركات والعمليات', Icons.history, MoldatkTheme.blue),
  generator('مواصفات المولد', Icons.bolt_outlined, Colors.orange),
  cabins(
    'الخطوط والكابينات',
    Icons.electrical_services_outlined,
    MoldatkTheme.cyan,
  ),
  collectors(
    'حسابات الجباة وصلاحياتهم',
    Icons.badge_outlined,
    Colors.deepPurple,
  ),
  printing('الطباعة والإيصالات', Icons.print_outlined, MoldatkTheme.blue),
  security('الأمان والبصمة', Icons.fingerprint, MoldatkTheme.blue),
  backup(
    'النسخ الاحتياطي والبيانات',
    Icons.storage_outlined,
    MoldatkTheme.cyan,
  );

  const _SettingsSection(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

class OfflineDemoSettings extends StatefulWidget {
  const OfflineDemoSettings({
    required this.ledger,
    required this.onChanged,
    required this.onOpenCollector,
    required this.onRestore,
    this.startInCashbox = false,
    this.startInPricing = false,
    this.biometricEnabled = false,
    this.onConfigureBiometrics,
    this.onLock,
    super.key,
  });

  final OfflineDemoLedger ledger;
  final VoidCallback onChanged;
  final ValueChanged<DemoCollector> onOpenCollector;
  final ValueChanged<OfflineDemoLedger> onRestore;
  final bool startInCashbox;
  final bool startInPricing;
  final bool biometricEnabled;
  final ValueChanged<bool>? onConfigureBiometrics;
  final VoidCallback? onLock;

  @override
  State<OfflineDemoSettings> createState() => _OfflineDemoSettingsState();
}

class _OfflineDemoSettingsState extends State<OfflineDemoSettings> {
  late _SettingsSection? _section = widget.startInPricing
      ? _SettingsSection.monthlyTariffs
      : widget.startInCashbox
      ? _SettingsSection.cashbox
      : null;
  OfflineDemoLedger get ledger => widget.ledger;

  void onChanged() => widget.onChanged();

  Future<void> _editCabin(BuildContext context, DemoCabin? cabin) async {
    var name = cabin?.name ?? '';
    var capacity = cabin?.capacity.toString() ?? '';
    final form = GlobalKey<FormState>();
    final result = await showDialog<(String, int)>(
      context: context,
      builder: (context) => MoldatkDialog(
        icon: Icons.electrical_services_outlined,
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

  Future<void> _editTier(BuildContext context, String? tier) async {
    var name = ledger.tierLabels[tier] ?? '';
    var rateInput = ledger.newInvoiceRates[tier]?.toString() ?? '';
    var feeInput = tier == null ? '0' : ledger.fixedFeeFor(tier).toString();
    final form = GlobalKey<FormState>();
    final value = await showDialog<(String, int, int)>(
      context: context,
      builder: (context) => MoldatkDialog(
        icon: Icons.layers_outlined,
        title: Text(tier == null ? 'إضافة نوع اشتراك' : 'تعديل نوع الاشتراك'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: name,
                  decoration: const InputDecoration(
                    labelText: 'اسم نوع الاشتراك',
                  ),
                  onChanged: (value) => name = value,
                  validator: (_) =>
                      name.trim().isEmpty || name.trim().length > 60
                      ? 'أدخل اسماً لا يتجاوز ٦٠ حرفاً'
                      : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  initialValue: rateInput,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سعر الأمبير بالدينار',
                  ),
                  onChanged: (value) => rateInput = value,
                  validator: (_) {
                    final value = parseTariffAmount(rateInput);
                    return value == null || value < 1 || value > 1000000
                        ? 'أدخل سعراً بين ١ و١٬٠٠٠٬٠٠٠'
                        : null;
                  },
                ),
                const SizedBox(height: 8),
                TextFormField(
                  initialValue: feeInput,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'رسم ثابت على الفاتورة',
                  ),
                  onChanged: (value) => feeInput = value,
                  validator: (_) {
                    final value = parseTariffAmount(feeInput);
                    return value == null || value < 0 || value > 1000000
                        ? 'أدخل رسماً بين صفر و١٬٠٠٠٬٠٠٠'
                        : null;
                  },
                ),
                const SizedBox(height: 8),
                const Text('الأسعار الجديدة تنطبق على الفواتير الجديدة.'),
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
                Navigator.pop(context, (
                  name,
                  parseTariffAmount(rateInput)!,
                  parseTariffAmount(feeInput)!,
                ));
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (!context.mounted || value == null) return;
    try {
      ledger.saveSubscriptionType(
        tier: tier,
        name: value.$1,
        rate: value.$2,
        fixedFee: value.$3,
      );
      onChanged();
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر حفظ نوع الاشتراك. تحقق من تكرار الاسم.'),
        ),
      );
    }
  }

  Future<void> _previewMonth(
    BuildContext context,
    String target, {
    bool useSavedRates = false,
  }) async {
    try {
      if (target == ledger.activeMonth) {
        await _previewActiveTariff(
          context,
          target,
          useSavedRates: useSavedRates,
        );
        return;
      }
      final p = ledger.previewMonth(target);
      final skipsMonths = target != ledger.nextMonth;
      final expected = ledger.savedOperations;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => MoldatkDialog(
          icon: Icons.calendar_month_outlined,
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
                if (skipsMonths)
                  const Text(
                    'يفتح الاعتماد الشهر المختار مباشرة. تبقى الأشهر المتخطاة بلا فواتير.',
                  ),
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
      ledger.activateMonth(p.month, expectedOperations: expected);
      onChanged();
    } on FormatException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('راجع أسعار الشهر والخصومات.')),
      );
    }
  }

  Future<void> _previewActiveTariff(
    BuildContext context,
    String target, {
    required bool useSavedRates,
  }) async {
    final preview = ledger.previewActiveTariff(
      target,
      useSavedRates: useSavedRates,
    );
    final expected = ledger.savedOperations;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => MoldatkDialog(
        icon: Icons.price_change_outlined,
        title: const Text('اعتماد تسعيرة الشهر النشط'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _moneyRow('المبلغ الكلي قبل الاعتماد', preview.before),
            _moneyRow('المبلغ الكلي بعد الاعتماد', preview.after),
            if (useSavedRates)
              Text('تطبيق أسعار أنواع الاشتراكات المحفوظة على شهر $target.'),
            ListTile(
              title: const Text('الفواتير التي ستتحدّث'),
              trailing: Text('${preview.count}'),
            ),
            const Text(
              'تُحدّث الفواتير غير المسددة التي لم يصدر لها وصل. تُحفظ مبالغ الفواتير المدفوعة والجزئية.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('اعتماد التسعيرة وتحديث الإجمالي'),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    ledger.applyActiveTariff(
      target,
      expectedOperations: expected,
      useSavedRates: useSavedRates,
    );
    onChanged();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم اعتماد التسعيرة وتحديث المبلغ الكلي.')),
    );
  }

  Future<void> _resetCashbox(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => MoldatkDialog(
        icon: Icons.account_balance_wallet_outlined,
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

  Widget _sectionLink(_SettingsSection section, String subtitle) => ListTile(
    leading: _icon(section.icon, section.color),
    title: Text(
      section.label,
      style: const TextStyle(fontWeight: FontWeight.w800),
    ),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => setState(() => _section = section),
  );

  List<Widget> _menu() => [
    _heading('المالية والتقارير'),
    Card(
      child: Column(
        children: [
          _sectionLink(_SettingsSection.reports, 'التقارير الشهرية والسنوية'),
          _sectionLink(
            _SettingsSection.tariffs,
            'أنواع الاشتراك ومعاينة الشهر الجديد',
          ),
          _sectionLink(_SettingsSection.cashbox, 'رصيد القاصة والسحوبات'),
          _sectionLink(
            _SettingsSection.activity,
            'التسديدات والإلغاءات والتعديلات',
          ),
        ],
      ),
    ),
    _heading('المولد والشبكة'),
    Card(
      child: Column(
        children: [
          _sectionLink(_SettingsSection.generator, 'المحرك والقدرة والوقود'),
          _sectionLink(
            _SettingsSection.cabins,
            'السعات والحمل وتوزيع المشتركين',
          ),
        ],
      ),
    ),
    _heading('الإدارة والطباعة'),
    Card(
      child: Column(
        children: [
          _sectionLink(
            _SettingsSection.collectors,
            'إدارة الحسابات وتوزيع الكابينات',
          ),
          _sectionLink(
            _SettingsSection.printing,
            'قالب الوصل وفحص طابعة SUNMI',
          ),
          if (widget.onConfigureBiometrics != null)
            _sectionLink(_SettingsSection.security, 'قفل التجربة بهوية الجهاز'),
        ],
      ),
    ),
    _heading('النسخ والبيانات'),
    Card(
      child: _sectionLink(
        _SettingsSection.backup,
        'تصدير نسخة محلية أو استعادتها',
      ),
    ),
  ];

  Widget _reports() {
    final report = ledger.report;
    final months = ledger.invoiceMonths;
    return Column(
      children: [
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
                  'تُحسب المجاميع السنوية حسب شهر إصدار الفاتورة.',
                ),
              ),
              for (final year in ledger.invoiceYears.reversed) ...[
                ListTile(
                  title: Text('سنة ${year.period}'),
                  subtitle: Text('عدد الفواتير: ${year.count}'),
                ),
                _moneyRow('إجمالي الاستحقاق', year.charges),
                _moneyRow('المخصص للتسديد', year.paid),
                _moneyRow('الدين المتبقي', year.outstanding),
                for (final month in months.reversed)
                  if (month.period.startsWith(year.period))
                    ExpansionTile(
                      title: Text(month.period),
                      subtitle: Text(
                        LegacyOwnerDashboard.money(month.outstanding),
                      ),
                      children: [
                        _moneyRow('استحقاق الفواتير', month.charges),
                        _moneyRow('المخصص للتسديد', month.paid),
                        _moneyRow('المتبقي', month.outstanding),
                      ],
                    ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _tariffs(BuildContext context) => [
    if (ledger.hasUnappliedSavedRates)
      FilledButton(
        onPressed: () =>
            _previewMonth(context, ledger.activeMonth, useSavedRates: true),
        child: const Text('تطبيق الأسعار المحفوظة على الشهر النشط'),
      ),
    Card(
      child: _sectionLink(
        _SettingsSection.monthlyTariffs,
        'اختر الشهر والسنة وحدد سعر كل نوع اشتراك',
      ),
    ),
    Card(
      child: ListTile(
        leading: _icon(Icons.calendar_month_outlined, MoldatkTheme.blue),
        title: const Text('معاينة الشهر الجديد'),
        subtitle: const Text('معاينة الفواتير قبل اعتماد الشهر'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _previewMonth(context, ledger.nextMonth),
      ),
    ),
    _heading('أنواع الاشتراكات'),
    FilledButton.icon(
      onPressed: () => _editTier(context, null),
      icon: const Icon(Icons.add),
      label: const Text('إضافة نوع اشتراك'),
    ),
    Card(
      child: Column(
        children: [
          for (final tier in ledger.tierLabels.entries)
            ListTile(
              title: Text(tier.value),
              subtitle: Text(
                ledger.newInvoiceRates[tier.key] == null
                    ? 'السعر غير محدد'
                    : '${LegacyOwnerDashboard.money(ledger.newInvoiceRates[tier.key])} للأمبير'
                          '${ledger.fixedFeeFor(tier.key) == 0 ? "" : " · رسم ثابت ${LegacyOwnerDashboard.money(ledger.fixedFeeFor(tier.key))}"}',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _editTier(context, tier.key),
            ),
          const ListTile(
            title: Text('مجاني'),
            subtitle: Text('من خلال الإعفاء التجريبي للمشترك'),
          ),
        ],
      ),
    ),
    const Padding(
      padding: EdgeInsets.all(8),
      child: Text('التسعيرة الجديدة تُطبّق على الفواتير الجديدة.'),
    ),
  ];

  Widget _cashbox(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Card(
        color: MoldatkTheme.navy,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('رصيد القاصة', style: TextStyle(color: Colors.white)),
              Text(
                LegacyOwnerDashboard.money(ledger.cashBalance),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: MoldatkTheme.gold,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
      Card(child: _cashboxActions(context)),
    ],
  );

  Widget _cashboxActions(BuildContext context) => Column(
    children: [
      _moneyRow('إجمالي السحوبات', ledger.withdrawn),
      for (var i = 0; i < ledger.withdrawals.length; i++)
        _moneyRow('تصفير ${i + 1}', ledger.withdrawals[i]),
      Padding(
        padding: const EdgeInsets.all(8),
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: ledger.cashBalance > 0
              ? () => _resetCashbox(context)
              : null,
          child: const Text('تصفير الصندوق'),
        ),
      ),
    ],
  );

  List<Widget> _cabins(BuildContext context) => [
    FilledButton.icon(
      onPressed: () => _editCabin(context, null),
      icon: const Icon(Icons.add),
      label: const Text('إضافة كابينة'),
    ),
    Card(
      child: Column(
        children: [
          for (final cabin in ledger.cabins)
            ListTile(
              leading: _icon(
                Icons.electrical_services_outlined,
                MoldatkTheme.cyan,
              ),
              title: Text(cabin.name),
              subtitle: Text(
                'الحمل: ${ledger.cabinLoad(cabin.id)} / ${cabin.capacity} أمبير',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _editCabin(context, cabin),
            ),
        ],
      ),
    ),
  ];

  List<Widget> _contents(BuildContext context, _SettingsSection section) =>
      switch (section) {
        _SettingsSection.reports => [_reports()],
        _SettingsSection.tariffs => _tariffs(context),
        _SettingsSection.monthlyTariffs => [
          OfflineDemoMonthlyTariffs(
            ledger: ledger,
            initialMonth: widget.startInPricing ? ledger.activeMonth : null,
            onPreview: (month) => _previewMonth(context, month),
            onPreviewSavedRates: () =>
                _previewMonth(context, ledger.activeMonth, useSavedRates: true),
          ),
        ],
        _SettingsSection.cashbox => [_cashbox(context)],
        _SettingsSection.activity => [OfflineDemoActivity(ledger: ledger)],
        _SettingsSection.generator => [
          OfflineDemoGeneratorForm(ledger: ledger, onSaved: onChanged),
        ],
        _SettingsSection.cabins => _cabins(context),
        _SettingsSection.collectors => [
          OfflineDemoCollectors(
            ledger: ledger,
            onChanged: onChanged,
            onOpen: widget.onOpenCollector,
          ),
        ],
        _SettingsSection.printing => [
          _heading('قالب الوصل التجريبي'),
          OfflineDemoReceiptTemplateForm(ledger: ledger),
          _heading('فحص الطابعة'),
          const SunmiDiagnosticPanel(),
        ],
        _SettingsSection.security => [
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: _icon(Icons.fingerprint, MoldatkTheme.blue),
                  title: const Text('فتح التجربة المحلية بالبصمة'),
                  value: widget.biometricEnabled,
                  onChanged: widget.onConfigureBiometrics,
                ),
                if (widget.biometricEnabled)
                  OutlinedButton(
                    onPressed: widget.onLock,
                    child: const Text('قفل التجربة الآن'),
                  ),
              ],
            ),
          ),
        ],
        _SettingsSection.backup => [
          OfflineDemoBackupControls(
            ledger: ledger,
            onRestore: widget.onRestore,
          ),
        ],
      };

  void _returnToMenu() => setState(() {
    _section = _section == _SettingsSection.monthlyTariffs
        ? _SettingsSection.tariffs
        : null;
  });

  @override
  Widget build(BuildContext context) {
    final section = _section;
    return PopScope(
      canPop: section == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _section != null) _returnToMenu();
      },
      child: ListView(
        key: ValueKey(section),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
        children: [
          if (section == null)
            ..._menu()
          else ...[
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: section == _SettingsSection.monthlyTariffs
                        ? 'رجوع إلى التسعيرة'
                        : 'رجوع إلى الإعدادات',
                    icon: const BackButtonIcon(),
                    onPressed: _returnToMenu,
                  ),
                  Expanded(
                    child: Text(
                      section.label,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
            ),
            ..._contents(context, section),
          ],
        ],
      ),
    );
  }
}
