import 'package:flutter/material.dart';

import '../../auth/presentation/legacy_generator_monitor.dart';
import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../../auth/presentation/legacy_owner_navigation.dart';
import '../../settings/domain/tariff_amount_input.dart';
import '../domain/offline_demo_ledger.dart';

/// Local interactive demo only; never receives a server gateway.
class OfflineDemoScreen extends StatefulWidget {
  const OfflineDemoScreen({super.key});

  @override
  State<OfflineDemoScreen> createState() => _OfflineDemoScreenState();
}

class _OfflineDemoScreenState extends State<OfflineDemoScreen> {
  final _ledger = OfflineDemoLedger();
  var _tab = LegacyOwnerTab.home;
  var _query = '';
  int? _selectedId;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _select(LegacyOwnerTab tab) => setState(() {
    _selectedId = null;
    _tab = tab;
  });

  void _notice(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _add() async {
    var name = '';
    var amps = '';
    final form = GlobalKey<FormState>();
    final result = await showDialog<(String, int)>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إضافة مشترك تجريبي'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  decoration: const InputDecoration(labelText: 'اسم المشترك'),
                  onChanged: (v) => name = v,
                  validator: (v) => name.trim().isEmpty || name.length > 100
                      ? 'أدخل اسماً صحيحاً'
                      : null,
                ),
                TextFormField(
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'الأمبيرات'),
                  onChanged: (v) => amps = v,
                  validator: (v) {
                    final n = parseTariffAmount(amps);
                    return n == null || n < 1 || n > 100
                        ? 'أدخل عدداً من 1 إلى 100'
                        : null;
                  },
                ),
                const Text('التسعيرة التجريبية: 10000 د.ع للأمبير'),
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
                Navigator.pop(context, (name, parseTariffAmount(amps)!));
              }
            },
            child: const Text('حفظ تجريبي'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    try {
      setState(() {
        _ledger.add(result.$1, result.$2);
        _query = '';
        _search.clear();
        _selectedId = null;
        _tab = LegacyOwnerTab.subscribers;
      });
    } on FormatException {
      _notice('تعذر إضافة المشترك التجريبي.');
    }
  }

  Future<void> _collect(DemoSubscriber s) async {
    var amount = '';
    final form = GlobalKey<FormState>();
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.name),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('المتبقي: ${LegacyOwnerDashboard.money(s.remaining)}'),
              TextFormField(
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'مبلغ التسديد'),
                onChanged: (v) => amount = v,
                validator: (v) {
                  final n = parseTariffAmount(amount);
                  return n == null || n < 1 || n > s.remaining
                      ? 'المبلغ يجب أن يكون موجباً ولا يتجاوز الدين'
                      : null;
                },
              ),
              const Text('محاكاة فقط، لا تُسجل دفعة حقيقية.'),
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
                Navigator.pop(context, parseTariffAmount(amount)!);
              }
            },
            child: const Text('تأكيد التسديد التجريبي'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    try {
      setState(() => _ledger.collect(s.id, result));
    } on FormatException {
      _notice('تعذر التسديد التجريبي.');
    }
  }

  Future<void> _rename(DemoSubscriber s) async {
    var name = s.name;
    final form = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تعديل اسم المشترك'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: s.name,
            decoration: const InputDecoration(labelText: 'الاسم'),
            onChanged: (v) => name = v,
            validator: (v) => name.trim().isEmpty || name.length > 100
                ? 'أدخل اسماً صحيحاً'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, name);
            },
            child: const Text('حفظ تجريبي'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    try {
      setState(() => _ledger.rename(s.id, result));
    } on FormatException {
      _notice('تعذر تعديل الاسم.');
    }
  }

  Future<void> _reverse(DemoReceipt receipt) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إلغاء تسديد تجريبي'),
        content: Text(
          'إلغاء الإيصال رقم ${receipt.id} بقيمة '
          '${LegacyOwnerDashboard.money(receipt.amount)}؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد الإلغاء التجريبي'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      setState(() => _ledger.reverse(receipt.id));
    } on FormatException {
      _notice('تعذر إلغاء الإيصال.');
    }
  }

  Widget _subscriberDetail(DemoSubscriber s) {
    final receipts = _ledger.receipts.where((r) => r.subscriberId == s.id);
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        TextButton.icon(
          onPressed: () => setState(() => _selectedId = null),
          icon: const Icon(Icons.arrow_back),
          label: const Text('الرجوع للمشتركين'),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(s.name),
            subtitle: Text('رقم تجريبي: ${s.id} — ${s.amperes} أمبير'),
            trailing: IconButton(
              onPressed: () => _rename(s),
              tooltip: 'تعديل اسم المشترك',
              icon: const Icon(Icons.edit_outlined),
            ),
          ),
        ),
        ListTile(
          title: const Text('فاتورة الشهر'),
          subtitle: const Text(OfflineDemoLedger.month),
          trailing: Text(LegacyOwnerDashboard.money(s.charge)),
        ),
        ListTile(
          title: const Text('المسدد'),
          trailing: Text(LegacyOwnerDashboard.money(s.paid)),
        ),
        ListTile(
          title: const Text('المتبقي'),
          trailing: Text(LegacyOwnerDashboard.money(s.remaining)),
        ),
        FilledButton(
          onPressed: s.remaining == 0 ? null : () => _collect(s),
          child: const Text('تسديد تجريبي'),
        ),
        const Divider(),
        const Text('الإيصالات التجريبية لهذه الجلسة'),
        if (receipts.isEmpty) const Text('لا توجد إيصالات جديدة.'),
        for (final r in receipts)
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: Text('إيصال ${r.id}'),
            subtitle: Text(LegacyOwnerDashboard.money(r.amount)),
            trailing: r.reversed
                ? const Text('ملغى')
                : TextButton(
                    onPressed: () => _reverse(r),
                    child: const Text('إلغاء التسديد'),
                  ),
          ),
      ],
    );
  }

  Widget _subscribers() {
    final id = _selectedId;
    if (id != null) return _subscriberDetail(_ledger.subscriber(id));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(
              labelText: 'بحث عن مشترك',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final s in _ledger.subscribers)
                if (s.name.contains(_query))
                  ListTile(
                    title: Text(s.name),
                    subtitle: Text('${s.amperes} أمبير'),
                    trailing: Text(LegacyOwnerDashboard.money(s.remaining)),
                    onTap: () => setState(() => _selectedId = s.id),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = _ledger.report;
    return Scaffold(
      appBar: AppBar(title: const Text('مولدتك — تجربة محلية')),
      bottomNavigationBar: LegacyOwnerNavigation(
        selected: _tab,
        onHome: () => _select(LegacyOwnerTab.home),
        onSubscribers: () => _select(LegacyOwnerTab.subscribers),
        onAdd: _add,
        onSettings: () => _select(LegacyOwnerTab.settings),
        onGenerator: () => _select(LegacyOwnerTab.generator),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('بيانات وهمية مؤقتة — بدون اتصال بالسيرفر'),
            ),
            Expanded(
              child: switch (_tab) {
                LegacyOwnerTab.home => ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    LegacyOwnerDashboard(
                      report: report,
                      balance: report.paid,
                      onSubscribers: () => _select(LegacyOwnerTab.subscribers),
                      onRefresh: () => setState(() {}),
                      onCashbox: () => _select(LegacyOwnerTab.settings),
                      onAdd: _add,
                      onPricing: null,
                    ),
                  ],
                ),
                LegacyOwnerTab.subscribers => _subscribers(),
                LegacyOwnerTab.settings => ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    const Text('التقارير والقاصة التجريبية'),
                    ListTile(
                      title: const Text('إجمالي المقبوض'),
                      trailing: Text(LegacyOwnerDashboard.money(report.paid)),
                    ),
                    ListTile(
                      title: const Text('إجمالي الديون'),
                      trailing: Text(
                        LegacyOwnerDashboard.money(report.outstanding),
                      ),
                    ),
                    ListTile(
                      title: const Text('عدد المشتركين'),
                      trailing: Text('${report.subscribers}'),
                    ),
                    const Text('لا يتم حفظ البيانات بعد إغلاق التطبيق.'),
                  ],
                ),
                LegacyOwnerTab.generator => ListView(
                  padding: const EdgeInsets.all(14),
                  children: const [LegacyGeneratorMonitor()],
                ),
                LegacyOwnerTab.add => const SizedBox.shrink(),
              },
            ),
          ],
        ),
      ),
    );
  }
}
