import 'package:flutter/material.dart';

import '../../auth/presentation/legacy_generator_monitor.dart';
import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../../auth/presentation/legacy_owner_navigation.dart';
import '../../settings/domain/tariff_amount_input.dart';
import '../data/offline_demo_store.dart';
import '../domain/offline_demo_ledger.dart';
import 'offline_demo_receipt.dart';
import 'offline_demo_settings.dart';

/// Local interactive demo only; never receives a server gateway.
class OfflineDemoScreen extends StatefulWidget {
  const OfflineDemoScreen({this.openLedger, super.key});

  final Future<OfflineDemoLedger> Function()? openLedger;

  @override
  State<OfflineDemoScreen> createState() => _OfflineDemoScreenState();
}

class _OfflineDemoScreenState extends State<OfflineDemoScreen> {
  OfflineDemoLedger? _ledger;
  bool _failed = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final open = widget.openLedger ?? OfflineDemoStore.openOnDevice;
      final ledger = await open();
      if (!mounted) return;
      setState(() {
        _ledger = ledger;
        _failed = false;
        _loading = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _retry() {
    if (_loading) return;
    setState(() {
      _failed = false;
      _loading = true;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final ledger = _ledger;
    if (ledger != null) return _OfflineDemoOwnerScreen(ledger: ledger);
    return Scaffold(
      appBar: AppBar(title: const Text('مولدتك — تجربة محلية')),
      body: Center(
        child: _failed
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('تعذر فتح بيانات التجربة المحلية.'),
                  const Text('لم يتم حذف البيانات أو استبدالها.'),
                  OutlinedButton(
                    onPressed: _retry,
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              )
            : const CircularProgressIndicator(),
      ),
    );
  }
}

class _OfflineDemoOwnerScreen extends StatefulWidget {
  const _OfflineDemoOwnerScreen({required this.ledger});

  final OfflineDemoLedger ledger;

  @override
  State<_OfflineDemoOwnerScreen> createState() =>
      _OfflineDemoOwnerScreenState();
}

class _OfflineDemoOwnerScreenState extends State<_OfflineDemoOwnerScreen> {
  OfflineDemoLedger get _ledger => widget.ledger;
  var _tab = LegacyOwnerTab.home;
  var _query = '';
  var _payment = DemoPaymentFilter.all;
  int? _cabinFilter;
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

  void _openFiltered(DemoPaymentFilter payment) => setState(() {
    _selectedId = null;
    _query = '';
    _search.clear();
    _payment = payment;
    _cabinFilter = null;
    _tab = LegacyOwnerTab.subscribers;
  });

  static String _paymentLabel(DemoPaymentFilter payment) => switch (payment) {
    DemoPaymentFilter.all => 'كل الحالات',
    DemoPaymentFilter.paid => 'مسدد بالكامل',
    DemoPaymentFilter.partial => 'مسدد جزئياً',
    DemoPaymentFilter.unpaid => 'غير مسدد',
    DemoPaymentFilter.outstanding => 'عليه دين',
    DemoPaymentFilter.free => 'معفى',
  };

  void _notice(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _add() async {
    var name = '';
    var amps = '';
    var cabinId = _ledger.cabins.first.id;
    var tier = 'normal';
    final form = GlobalKey<FormState>();
    final result = await showDialog<(String, int, int, String)>(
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
                DropdownButtonFormField<int>(
                  initialValue: cabinId,
                  decoration: const InputDecoration(labelText: 'الكابينة'),
                  items: [
                    for (final c in _ledger.cabins)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => cabinId = v ?? cabinId,
                ),
                DropdownButtonFormField<String>(
                  initialValue: tier,
                  decoration: const InputDecoration(labelText: 'نوع الاشتراك'),
                  items: [
                    for (final entry in _ledger.newInvoiceRates.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(
                          '${OfflineDemoLedger.tierLabels[entry.key]} — '
                          '${entry.value} د.ع',
                        ),
                      ),
                  ],
                  onChanged: (v) => tier = v ?? tier,
                ),
                const Text('يمكن ضبط أسعار الأنواع من الإعدادات.'),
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
                  parseTariffAmount(amps)!,
                  cabinId,
                  tier,
                ));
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
        _ledger.add(result.$1, result.$2, cabinId: result.$3, tier: result.$4);
        _query = '';
        _search.clear();
        _payment = DemoPaymentFilter.all;
        _cabinFilter = null;
        _selectedId = null;
        _tab = LegacyOwnerTab.subscribers;
      });
    } on FormatException {
      _notice('تعذر إضافة المشترك التجريبي.');
    }
  }

  Future<void> _collect(DemoSubscriber s) async {
    var amount = '';
    final outstanding = _ledger.outstandingFor(s);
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
              Text('المتبقي: ${LegacyOwnerDashboard.money(outstanding)}'),
              TextFormField(
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'مبلغ التسديد'),
                onChanged: (v) => amount = v,
                validator: (v) {
                  final n = parseTariffAmount(amount);
                  return n == null || n < 1 || n > outstanding
                      ? 'المبلغ يجب أن يكون موجباً ولا يتجاوز الدين'
                      : null;
                },
              ),
              const Text('الأقدم أولاً. محاكاة فقط، لا تُسجل دفعة حقيقية.'),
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

  Future<void> _editProfile(DemoSubscriber s) async {
    var name = s.name;
    var phone = s.phone;
    final form = GlobalKey<FormState>();
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تعديل بيانات المشترك'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: s.name,
                  decoration: const InputDecoration(labelText: 'الاسم'),
                  onChanged: (v) => name = v,
                  validator: (v) => name.trim().isEmpty || name.length > 100
                      ? 'أدخل اسماً صحيحاً'
                      : null,
                ),
                TextFormField(
                  initialValue: s.phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'رقم هاتف تجريبي',
                  ),
                  onChanged: (v) => phone = v,
                  validator: (v) => phone.trim().runes.length > 40
                      ? 'رقم الهاتف طويل جداً'
                      : null,
                ),
                const Text('لا تدخل بيانات مشتركين حقيقيين.'),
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
                Navigator.pop(context, (name, phone));
              }
            },
            child: const Text('حفظ تجريبي'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    try {
      setState(() => _ledger.editProfile(s.id, result.$1, result.$2));
    } on FormatException {
      _notice('تعذر تعديل بيانات المشترك.');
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

  Future<void> _move(DemoSubscriber s) async {
    final id = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('نقل المشترك إلى كابينة'),
        children: [
          for (final c in _ledger.cabins)
            if (c.id != s.cabinId)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, c.id),
                child: Text(c.name),
              ),
        ],
      ),
    );
    if (!mounted || id == null) return;
    try {
      setState(() => _ledger.move(s.id, id));
    } on FormatException {
      _notice('تعذر النقل: تحقق من سعة الكابينة.');
    }
  }

  Future<void> _editAmperes(DemoSubscriber s) async {
    var amps = s.amperes.toString();
    final form = GlobalKey<FormState>();
    final next = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تعديل الأمبيرات التجريبية'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: amps,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'الأمبيرات'),
                onChanged: (value) => amps = value,
                validator: (_) {
                  final n = parseTariffAmount(amps);
                  if (n == null) return 'أدخل عدداً صحيحاً';
                  try {
                    _ledger.previewAmperes(s.id, n);
                    return null;
                  } on FormatException {
                    return 'العدد أو سعة الكابينة غير صالح';
                  }
                },
              ),
              const Text('تُحتسب الفاتورة غير المسددة بسعرها الأصلي.'),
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
                Navigator.pop(context, parseTariffAmount(amps));
              }
            },
            child: const Text('معاينة'),
          ),
        ],
      ),
    );
    if (!mounted || next == null) return;
    try {
      final charge = _ledger.previewAmperes(s.id, next);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تأكيد تعديل الأمبيرات'),
          content: Text(
            'الفاتورة السابقة: ${LegacyOwnerDashboard.money(s.charge)}\n'
            'الفاتورة الجديدة: ${LegacyOwnerDashboard.money(charge)}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('رجوع'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حفظ تجريبي'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      setState(() => _ledger.changeAmperes(s.id, next));
    } on FormatException {
      if (mounted) _notice('تعذر تعديل الأمبيرات.');
    }
  }

  Future<void> _editDiscount(DemoSubscriber s) async {
    var input = s.discountHalfAmperes.toString();
    final form = GlobalKey<FormState>();
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('خصم الأمبيرات التجريبي'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('كل وحدة خصم تساوي نصف أمبير؛ 2 تعني أمبيراً.'),
              TextFormField(
                initialValue: input,
                keyboardType: TextInputType.number,
                onChanged: (v) => input = v,
                decoration: const InputDecoration(labelText: 'وحدات الخصم'),
                validator: (_) {
                  final n = parseTariffAmount(input);
                  if (n == null) return 'أدخل عدداً صحيحاً';
                  try {
                    _ledger.previewDiscount(s.id, n);
                    return null;
                  } on FormatException {
                    return 'خصم غير صالح';
                  }
                },
              ),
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
            child: const Text('معاينة'),
          ),
        ],
      ),
    );
    if (!mounted || value == null) return;
    try {
      final charge = _ledger.previewDiscount(s.id, value);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تأكيد الخصم'),
          content: Text(
            'الفاتورة الجديدة: ${LegacyOwnerDashboard.money(charge)}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('رجوع'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حفظ تجريبي'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      setState(() => _ledger.setDiscount(s.id, value));
    } on FormatException {
      if (mounted) _notice('تعذر تعديل الخصم.');
    }
  }

  Future<void> _toggleExemption(DemoSubscriber s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.exempted ? 'إلغاء الإعفاء' : 'إعفاء تجريبي'),
        content: Text(
          s.exempted
              ? 'إعادة الفاتورة بسعرها الأصلي.'
              : 'تصبح الفاتورة صفراً دون تسجيل أي تسديد.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد تجريبي'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      setState(() => _ledger.setExemption(s.id, !s.exempted));
    } on FormatException {
      _notice('تعذر تعديل الإعفاء.');
    }
  }

  Future<void> _pricing() async {
    try {
      await editDemoRate(context, _ledger);
      if (mounted) setState(() {});
    } on FormatException {
      if (mounted) _notice('تعذر حفظ التسعيرة محلياً.');
    }
  }

  Widget _subscriberDetail(DemoSubscriber s) {
    final receipts = _ledger.receipts.where((r) => r.subscriberId == s.id);
    return ListView(
      key: ValueKey('offline-subscriber-detail-${s.id}'),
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
              onPressed: () => _editProfile(s),
              tooltip: 'تعديل بيانات المشترك',
              icon: const Icon(Icons.edit_outlined),
            ),
          ),
        ),
        ListTile(
          title: const Text('الهاتف التجريبي'),
          subtitle: Text(s.phone.isEmpty ? 'غير مسجل' : s.phone),
        ),
        ListTile(
          title: const Text('الكابينة'),
          subtitle: Text(_ledger.cabin(s.cabinId).name),
          trailing: TextButton(
            onPressed: () => _move(s),
            child: const Text('نقل'),
          ),
        ),
        ListTile(
          title: const Text('الأمبيرات'),
          subtitle: Text(
            _ledger.canChangeAmperes(s)
                ? '${s.amperes} أمبير'
                : '${s.amperes} أمبير — تعديل يتطلب مراجعة مالية',
          ),
          trailing: TextButton(
            onPressed: _ledger.canChangeAmperes(s)
                ? () => _editAmperes(s)
                : null,
            child: const Text('تعديل'),
          ),
        ),
        ListTile(
          title: const Text('نوع الاشتراك'),
          subtitle: Text(
            s.exempted ? 'مجاني' : OfflineDemoLedger.tierLabels[s.tier]!,
          ),
          trailing: Text(LegacyOwnerDashboard.money(s.invoiceRate)),
        ),
        ListTile(
          title: const Text('الخصم'),
          subtitle: Text(LegacyOwnerDashboard.money(s.discount)),
          trailing: TextButton(
            onPressed: _ledger.canChangeAmperes(s) && !s.exempted
                ? () => _editDiscount(s)
                : null,
            child: const Text('تعديل الخصم'),
          ),
        ),
        ListTile(
          title: const Text('الإعفاء'),
          subtitle: Text(s.exempted ? 'معفى' : 'غير معفى'),
          trailing: TextButton(
            onPressed:
                _ledger.canChangeAmperes(s) &&
                    s.discountHalfAmperes == 0 &&
                    _ledger.previousDebt(s.id) == 0
                ? () => _toggleExemption(s)
                : null,
            child: Text(s.exempted ? 'إلغاء الإعفاء' : 'إعفاء'),
          ),
        ),
        ListTile(
          title: const Text('فاتورة الشهر'),
          subtitle: Text(_ledger.activeMonth),
          trailing: Text(LegacyOwnerDashboard.money(s.charge)),
        ),
        ListTile(
          title: const Text('المسدد'),
          trailing: Text(LegacyOwnerDashboard.money(s.paid)),
        ),
        ListTile(
          title: const Text('الدين السابق'),
          trailing: Text(
            LegacyOwnerDashboard.money(_ledger.previousDebt(s.id)),
          ),
        ),
        ListTile(
          title: const Text('إجمالي المتبقي'),
          trailing: Text(LegacyOwnerDashboard.money(_ledger.outstandingFor(s))),
        ),
        FilledButton(
          onPressed: _ledger.outstandingFor(s) == 0 ? null : () => _collect(s),
          child: const Text('تسديد تجريبي'),
        ),
        ExpansionTile(
          title: const Text('سجل الفواتير'),
          children: [
            for (final i in _ledger.invoicesFor(s.id).reversed)
              ListTile(
                title: Text(i.month),
                subtitle: Text(
                  'الفاتورة: ${LegacyOwnerDashboard.money(i.total)}',
                ),
                trailing: Text(LegacyOwnerDashboard.money(i.remaining)),
              ),
          ],
        ),
        const Divider(),
        const Text('الإيصالات التجريبية المحلية'),
        if (receipts.isEmpty) const Text('لا توجد إيصالات جديدة.'),
        for (final r in receipts)
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: Text('إيصال ${r.id}'),
            subtitle: Text(LegacyOwnerDashboard.money(r.amount)),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OfflineDemoReceipt(receipt: r),
              ),
            ),
            trailing: r.reversed
                ? const Text('ملغى')
                : TextButton(
                    onPressed: _ledger.canReverse(r) ? () => _reverse(r) : null,
                    child: const Text('إلغاء التسديد'),
                  ),
          ),
      ],
    );
  }

  Widget _subscriberTile(DemoSubscriber s) => ListTile(
    key: ValueKey('offline-subscriber-${s.id}'),
    leading: IconButton(
      key: ValueKey('offline-open-subscriber-${s.id}'),
      tooltip: 'فتح تفاصيل المشترك',
      icon: const Icon(Icons.person_outline),
      onPressed: () => setState(() => _selectedId = s.id),
    ),
    title: Text(s.name),
    subtitle: Text(
      '${s.amperes} أمبير — ${_ledger.cabin(s.cabinId).name}\n'
      '${_paymentLabel(s.exempted
          ? DemoPaymentFilter.free
          : _ledger.outstandingFor(s) == 0
          ? DemoPaymentFilter.paid
          : s.paid == 0
          ? DemoPaymentFilter.unpaid
          : DemoPaymentFilter.partial)}',
    ),
    isThreeLine: true,
    trailing: Text(LegacyOwnerDashboard.money(_ledger.outstandingFor(s))),
    onTap: () => setState(() => _selectedId = s.id),
  );

  Widget _subscribers() {
    final id = _selectedId;
    if (id != null) return _subscriberDetail(_ledger.subscriber(id));
    final rows = _ledger.searchSubscribers(
      query: _query,
      payment: _payment,
      cabinId: _cabinFilter,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(
              labelText: 'بحث بالاسم أو الهاتف أو الرقم',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
        ),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PopupMenuButton<DemoPaymentFilter>(
              tooltip: 'تصفية حسب التسديد',
              initialValue: _payment,
              onSelected: (value) => setState(() => _payment = value),
              itemBuilder: (_) => [
                for (final value in DemoPaymentFilter.values)
                  PopupMenuItem(
                    value: value,
                    child: Text(_paymentLabel(value)),
                  ),
              ],
              child: Chip(
                avatar: const Icon(Icons.filter_list),
                label: Text(_paymentLabel(_payment)),
              ),
            ),
            PopupMenuButton<int>(
              tooltip: 'تصفية حسب الكابينة',
              initialValue: _cabinFilter ?? 0,
              onSelected: (value) =>
                  setState(() => _cabinFilter = value == 0 ? null : value),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 0, child: Text('كل الكابينات')),
                for (final c in _ledger.cabins)
                  PopupMenuItem(value: c.id, child: Text(c.name)),
              ],
              child: Chip(
                avatar: const Icon(Icons.electrical_services_outlined),
                label: Text(
                  _cabinFilter == null
                      ? 'كل الكابينات'
                      : _ledger.cabin(_cabinFilter!).name,
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text('النتائج: ${rows.length}'),
        ),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('لا يوجد مشترك مطابق للبحث.'))
              : rows.length <= 20
              ? SingleChildScrollView(
                  key: ValueKey('offline-results-$_query'),
                  child: Column(children: rows.map(_subscriberTile).toList()),
                )
              : ListView.builder(
                  key: ValueKey('offline-results-$_query'),
                  itemCount: rows.length,
                  itemBuilder: (context, index) => _subscriberTile(rows[index]),
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = _ledger.report;
    return Scaffold(
      key: const ValueKey('offline-owner-ready'),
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
              child: Text('بيانات وهمية محفوظة محلياً — بدون اتصال بالسيرفر'),
            ),
            Expanded(
              child: switch (_tab) {
                LegacyOwnerTab.home => SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: LegacyOwnerDashboard(
                    report: report,
                    balance: _ledger.cashBalance,
                    discount: _ledger.totalDiscount,
                    onSubscribers: () => _select(LegacyOwnerTab.subscribers),
                    onPaidSubscribers: () =>
                        _openFiltered(DemoPaymentFilter.paid),
                    onOutstandingSubscribers: () =>
                        _openFiltered(DemoPaymentFilter.outstanding),
                    onRefresh: () => setState(() {}),
                    onCashbox: () => _select(LegacyOwnerTab.settings),
                    onAdd: _add,
                    onPricing: _pricing,
                  ),
                ),
                LegacyOwnerTab.subscribers => _subscribers(),
                LegacyOwnerTab.settings => OfflineDemoSettings(
                  ledger: _ledger,
                  onChanged: () => setState(() {}),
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
