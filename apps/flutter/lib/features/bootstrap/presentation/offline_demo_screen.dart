import 'package:flutter/material.dart';

import '../../../app/moldatk_dialog.dart';

import '../../../app/moldatk_theme.dart';
import '../../auth/presentation/legacy_generator_monitor.dart';
import '../../auth/presentation/legacy_login_screen.dart' show MoldatkMark;
import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../../auth/presentation/legacy_owner_navigation.dart';
import '../../settings/domain/tariff_amount_input.dart';
import '../data/offline_demo_store.dart';
import '../domain/offline_demo_ledger.dart';
import 'offline_connection_button.dart';
import 'offline_demo_receipt.dart';
import 'offline_demo_settings.dart';
import 'preview_advertising.dart';

/// Local interactive demo only; never receives a server gateway.
class OfflineDemoScreen extends StatefulWidget {
  const OfflineDemoScreen({
    this.openLedger,
    this.showAccountChooser = false,
    this.biometricEnabled = false,
    this.onConfigureBiometrics,
    this.onLock,
    super.key,
  });

  final Future<OfflineDemoLedger> Function()? openLedger;
  final bool showAccountChooser;
  final bool biometricEnabled;
  final ValueChanged<bool>? onConfigureBiometrics;
  final VoidCallback? onLock;

  @override
  State<OfflineDemoScreen> createState() => _OfflineDemoScreenState();
}

class _OfflineDemoScreenState extends State<OfflineDemoScreen> {
  OfflineDemoLedger? _ledger;
  bool _failed = false;
  bool _loading = true;
  bool _entered = false;
  DemoCollector? _collector;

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
    if (ledger != null) {
      if (widget.showAccountChooser && !_entered) {
        return _accountChooser(ledger);
      }
      return _OfflineDemoOwnerScreen(
        ledger: ledger,
        collector: _collector,
        onExit: widget.showAccountChooser
            ? () {
                setState(() {
                  _entered = false;
                  _collector = null;
                });
                widget.onLock?.call();
              }
            : null,
        onRestore: (restored) => setState(() => _ledger = restored),
        biometricEnabled: widget.biometricEnabled,
        onConfigureBiometrics: widget.onConfigureBiometrics,
        onLock: widget.onLock,
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('مولدتك — تجربة محلية'),
        actions: const [OfflineConnectionButton()],
      ),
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

  Widget _accountChooser(OfflineDemoLedger ledger) => Scaffold(
    appBar: AppBar(
      title: const Text('مولدتك 4'),
      actions: const [OfflineConnectionButton()],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 16),
          const Center(child: MoldatkMark()),
          const SizedBox(height: 16),
          Text(
            'اختيار الحساب',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const Text('التجربة المحلية', textAlign: TextAlign.center),
          const SizedBox(height: 20),
          MoldatkChoiceTile(
            title: 'دخول التاجر',
            subtitle: 'المشتركون والتسعيرة والتقارير',
            icon: Icons.storefront_outlined,
            onTap: () => setState(() => _entered = true),
          ),
          for (final collector in ledger.collectors.where(
            (account) => account.active,
          ))
            MoldatkChoiceTile(
              title: collector.name,
              subtitle: 'حساب جابي',
              icon: Icons.badge_outlined,
              onTap: () => setState(() {
                _collector = collector;
                _entered = true;
              }),
            ),
          if (!ledger.collectors.any((collector) => collector.active))
            const ListTile(subtitle: Text('تضيف حساب جابي من إعدادات التاجر.')),
        ],
      ),
    ),
  );
}

class _OfflineDemoOwnerScreen extends StatefulWidget {
  const _OfflineDemoOwnerScreen({
    required this.ledger,
    this.onRestore,
    this.onExit,
    this.collector,
    this.biometricEnabled = false,
    this.onConfigureBiometrics,
    this.onLock,
  });

  final OfflineDemoLedger ledger;
  final ValueChanged<OfflineDemoLedger>? onRestore;
  final VoidCallback? onExit;
  final DemoCollector? collector;
  final bool biometricEnabled;
  final ValueChanged<bool>? onConfigureBiometrics;
  final VoidCallback? onLock;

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
  bool _settingsCashbox = false;
  bool _settingsPricing = false;
  final _search = TextEditingController();

  int? get _collectorId => widget.collector?.id;
  bool get _isOwner => _collectorId == null;

  bool _can(DemoCollectorPermission permission, [int? cabin]) {
    final id = _collectorId;
    return id == null || _ledger.collectorCan(id, permission, cabin: cabin);
  }

  bool _canRead(int cabin) {
    final id = _collectorId;
    return id == null || _ledger.collectorCabins(id).contains(cabin);
  }

  List<DemoCabin> get _visibleCabins =>
      _ledger.cabins.where((cabin) => _canRead(cabin.id)).toList();

  @override
  void initState() {
    super.initState();
    if (!_isOwner) _tab = LegacyOwnerTab.subscribers;
  }

  Future<void> _openCollector(DemoCollector collector) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            _OfflineDemoOwnerScreen(ledger: _ledger, collector: collector),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _select(
    LegacyOwnerTab tab, {
    bool cashbox = false,
    bool pricing = false,
  }) => setState(() {
    _selectedId = null;
    _settingsCashbox = cashbox;
    _settingsPricing = pricing;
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

  DemoPaymentFilter _statusOf(DemoSubscriber subscriber, int outstanding) {
    if (_ledger.isFree(subscriber)) return DemoPaymentFilter.free;
    if (outstanding == 0) return DemoPaymentFilter.paid;
    return _ledger.subscriberPaymentStatus(subscriber) == 'partial'
        ? DemoPaymentFilter.partial
        : DemoPaymentFilter.unpaid;
  }

  static Color _statusColor(DemoPaymentFilter status) => switch (status) {
    DemoPaymentFilter.paid => const Color(0xFF6EE7B7),
    DemoPaymentFilter.partial => const Color(0xFFFCD34D),
    DemoPaymentFilter.unpaid => const Color(0xFFFDA4AF),
    _ => const Color(0xFFCBD5E1),
  };

  void _notice(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _add() async {
    if (!_can(DemoCollectorPermission.add)) return;
    final allowedCabins = _visibleCabins;
    if (allowedCabins.isEmpty) return;
    var name = '';
    var amps = '';
    var cabinId = allowedCabins.first.id;
    var tier = 'normal';
    final tariffs = _ledger.invoiceTariffs;
    final form = GlobalKey<FormState>();
    final result = await showDialog<(String, int, int, String)>(
      context: context,
      builder: (context) => MoldatkDialog(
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
                  borderRadius: MoldatkTheme.menuRadius,
                  initialValue: cabinId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الكابينة'),
                  items: [
                    for (final c in allowedCabins)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(
                          c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => cabinId = v ?? cabinId,
                ),
                DropdownButtonFormField<String>(
                  borderRadius: MoldatkTheme.menuRadius,
                  initialValue: tier,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'نوع الاشتراك'),
                  items: [
                    for (final entry in tariffs.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(
                          '${_ledger.tierLabels[entry.key]} — '
                          '${entry.value.rate} د.ع',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
        _ledger.add(
          result.$1,
          result.$2,
          cabinId: result.$3,
          tier: result.$4,
          collectorId: _collectorId,
        );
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
    if (!_can(DemoCollectorPermission.collect, s.cabinId)) return;
    var amount = '';
    final outstanding = _ledger.outstandingFor(s);
    var method = DemoPaymentMethod.full;
    final form = GlobalKey<FormState>();
    final result = await showDialog<(DemoPaymentMethod, int)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => MoldatkDialog(
          icon: Icons.payments_outlined,
          title: const Text('تسجيل تسديد'),
          content: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    s.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('المبلغ المتبقي'),
                    subtitle: Text(
                      LegacyOwnerDashboard.money(outstanding),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<DemoPaymentMethod>(
                  initialValue: method,
                  isExpanded: true,
                  borderRadius: MoldatkTheme.menuRadius,
                  decoration: const InputDecoration(labelText: 'طريقة التسديد'),
                  items: [
                    for (final option in DemoPaymentMethod.values)
                      DropdownMenuItem(
                        value: option,
                        enabled:
                            option != DemoPaymentMethod.free ||
                            (_can(DemoCollectorPermission.exempt, s.cabinId) &&
                                s.paid == 0 &&
                                s.charge > 0),
                        child: Text(option.label),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      update(() {
                        method = value;
                        amount = '';
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                if (method == DemoPaymentMethod.partial ||
                    method == DemoPaymentMethod.lump)
                  TextFormField(
                    key: ValueKey(method),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'مبلغ التسديد',
                    ),
                    onChanged: (v) => amount = v,
                    validator: (v) {
                      final n = parseTariffAmount(amount);
                      return n == null ||
                              n < 1 ||
                              n > outstanding ||
                              (method == DemoPaymentMethod.partial &&
                                  n == outstanding)
                          ? (method == DemoPaymentMethod.partial
                                ? 'أدخل مبلغاً موجباً أقل من المتبقي'
                                : 'أدخل مبلغاً موجباً لا يتجاوز المتبقي')
                          : null;
                    },
                  ),
                Text(switch (method) {
                  DemoPaymentMethod.full =>
                    'المبلغ المستلم ${LegacyOwnerDashboard.money(outstanding)}',
                  DemoPaymentMethod.free =>
                    'المبلغ المستلم 0 د.ع. إعفاء فاتورة هذا الشهر وإشعار صاحب المولدة.',
                  DemoPaymentMethod.lump =>
                    'تصفية كامل الدين بالمبلغ المدخل وإشعار صاحب المولدة.',
                  DemoPaymentMethod.partial =>
                    'يُخصم المبلغ ويبقى الفرق ديناً.',
                }),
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
                  Navigator.pop(context, (
                    method,
                    switch (method) {
                      DemoPaymentMethod.full => outstanding,
                      DemoPaymentMethod.free => 0,
                      _ => parseTariffAmount(amount)!,
                    },
                  ));
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: MoldatkTheme.collectionGreen,
                foregroundColor: Colors.white,
              ),
              child: const Text('تأكيد التسديد التجريبي'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || result == null) return;
    try {
      if (_ledger.outstandingFor(_ledger.subscriber(s.id)) != outstanding) {
        _notice('تغيّر المبلغ المتبقي. افتح شاشة التسديد مرة ثانية.');
        return;
      }
      final receipt = _ledger.collect(
        s.id,
        result.$2,
        collectorId: _collectorId,
        method: result.$1,
      );
      setState(() {});
      if (_can(DemoCollectorPermission.receipts, s.cabinId)) {
        await _openReceipt(receipt);
      } else {
        _notice('تم تسجيل التسديد التجريبي.');
      }
    } on FormatException {
      _notice('تعذر التسديد التجريبي.');
    }
  }

  Future<void> _openReceipt(DemoReceipt receipt) async {
    final cabin = _ledger.subscriber(receipt.subscriberId).cabinId;
    if (!_can(DemoCollectorPermission.receipts, cabin)) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OfflineDemoReceipt(
          receipt: receipt,
          template: _ledger.receiptTemplate,
        ),
      ),
    );
  }

  Future<void> _editProfile(DemoSubscriber s) async {
    if (!_can(DemoCollectorPermission.edit, s.cabinId)) return;
    var name = s.name;
    var phone = s.phone;
    final form = GlobalKey<FormState>();
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (context) => MoldatkDialog(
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
      setState(
        () => _ledger.editProfile(
          s.id,
          result.$1,
          result.$2,
          collectorId: _collectorId,
        ),
      );
    } on FormatException {
      _notice('تعذر تعديل بيانات المشترك.');
    }
  }

  Future<void> _reverse(DemoReceipt receipt) async {
    if (!_can(
      DemoCollectorPermission.cancel,
      _ledger.subscriber(receipt.subscriberId).cabinId,
    )) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => MoldatkDialog(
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
      setState(() => _ledger.reverse(receipt.id, collectorId: _collectorId));
    } on FormatException {
      _notice('تعذر إلغاء الإيصال.');
    }
  }

  Future<void> _move(DemoSubscriber s) async {
    final id = await showDialog<int>(
      context: context,
      builder: (context) => MoldatkDialog(
        title: const Text('نقل المشترك إلى كابينة'),
        icon: Icons.electrical_services_outlined,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final c in _ledger.cabins)
              if (c.id != s.cabinId)
                MoldatkChoiceTile(
                  title: c.name,
                  subtitle: '${_ledger.cabinLoad(c.id)} من ${c.capacity} أمبير',
                  icon: Icons.electrical_services_outlined,
                  onTap: () => Navigator.pop(context, c.id),
                ),
          ],
        ),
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
      builder: (context) => MoldatkDialog(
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
        builder: (context) => MoldatkDialog(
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
      builder: (context) => MoldatkDialog(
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
        builder: (context) => MoldatkDialog(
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
    if (!_can(DemoCollectorPermission.exempt, s.cabinId)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => MoldatkDialog(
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
      setState(
        () =>
            _ledger.setExemption(s.id, !s.exempted, collectorId: _collectorId),
      );
    } on FormatException {
      _notice('تعذر تعديل الإعفاء.');
    }
  }

  Widget _subscriberDetail(DemoSubscriber s) {
    final receipts = _ledger.receipts.where((r) => r.subscriberId == s.id);
    final outstanding = _ledger.outstandingFor(s);
    final status = _statusOf(s, outstanding);
    final seeReceipt = _can(DemoCollectorPermission.receipts, s.cabinId);
    final cancelPayment = _can(DemoCollectorPermission.cancel, s.cabinId);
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
          color: MoldatkTheme.navy,
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            'رقم المشترك ${s.id} · ${s.amperes} أمبير',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    if (_can(DemoCollectorPermission.edit, s.cabinId))
                      IconButton(
                        onPressed: () => _editProfile(s),
                        tooltip: 'تعديل بيانات المشترك',
                        color: Colors.white,
                        icon: const Icon(Icons.edit_outlined),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text(
                      _paymentLabel(status),
                      style: TextStyle(
                        color: _statusColor(status),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'إجمالي المتبقي · ${LegacyOwnerDashboard.money(outstanding)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                if (outstanding > 0 &&
                    _can(DemoCollectorPermission.collect, s.cabinId)) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: MoldatkTheme.collectionGreen,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _collect(s),
                    icon: const Icon(Icons.payments_outlined),
                    label: const Text('تسديد تجريبي'),
                  ),
                ],
              ],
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
          trailing: !_isOwner
              ? null
              : TextButton(onPressed: () => _move(s), child: const Text('نقل')),
        ),
        ListTile(
          title: const Text('الأمبيرات'),
          subtitle: Text(
            _ledger.canChangeAmperes(s)
                ? '${s.amperes} أمبير'
                : '${s.amperes} أمبير — تعديل يتطلب مراجعة مالية',
          ),
          trailing: !_isOwner
              ? null
              : TextButton(
                  onPressed: _ledger.canChangeAmperes(s)
                      ? () => _editAmperes(s)
                      : null,
                  child: const Text('تعديل'),
                ),
        ),
        ListTile(
          title: const Text('نوع الاشتراك'),
          subtitle: Text(s.exempted ? 'مجاني' : _ledger.tierLabels[s.tier]!),
          trailing: Text(LegacyOwnerDashboard.money(s.invoiceRate)),
        ),
        ListTile(
          title: const Text('الخصم'),
          subtitle: Text(LegacyOwnerDashboard.money(s.discount)),
          trailing: !_isOwner
              ? null
              : TextButton(
                  onPressed: _ledger.canChangeAmperes(s) && !s.exempted
                      ? () => _editDiscount(s)
                      : null,
                  child: const Text('تعديل الخصم'),
                ),
        ),
        ListTile(
          title: const Text('الإعفاء'),
          subtitle: Text(s.exempted ? 'معفى' : 'غير معفى'),
          trailing: !_can(DemoCollectorPermission.exempt, s.cabinId)
              ? null
              : TextButton(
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
        if (seeReceipt || cancelPayment) ...[
          const Divider(),
          const Text('الإيصالات التجريبية المحلية'),
          if (receipts.isEmpty) const Text('لا توجد إيصالات جديدة.'),
          for (final r in receipts)
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text('إيصال ${r.id}'),
              subtitle: Text(LegacyOwnerDashboard.money(r.amount)),
              onTap: seeReceipt ? () => _openReceipt(r) : null,
              trailing: r.reversed
                  ? const Text('ملغى')
                  : !cancelPayment
                  ? null
                  : TextButton(
                      onPressed: _ledger.canReverse(r)
                          ? () => _reverse(r)
                          : null,
                      child: const Text('إلغاء التسديد'),
                    ),
            ),
        ],
      ],
    );
  }

  Widget _subscriberTile(DemoSubscriber s) {
    final outstanding = _ledger.outstandingFor(s);
    final status = _statusOf(s, outstanding);
    final paid = status == DemoPaymentFilter.paid;
    final (background, foreground) = switch (status) {
      DemoPaymentFilter.paid => (const Color(0xFF146447), Colors.white),
      DemoPaymentFilter.unpaid => (const Color(0xFF9E2942), Colors.white),
      DemoPaymentFilter.partial => (const Color(0xFFF2B544), MoldatkTheme.navy),
      _ => (const Color(0xFF475569), Colors.white),
    };
    return Padding(
      key: ValueKey('offline-subscriber-${s.id}'),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 7),
      child: Material(
        color: background,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: InkWell(
          key: ValueKey('offline-open-subscriber-${s.id}'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _selectedId = s.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  flex: 6,
                  child: _subscriberColumn(
                    s.name,
                    _paymentLabel(status),
                    foreground: foreground,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 3,
                  child: _subscriberColumn(
                    '${s.amperes} A',
                    'الأمبير',
                    foreground: foreground,
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: _subscriberColumn(
                    status == DemoPaymentFilter.free
                        ? 'إعفاء'
                        : LegacyOwnerDashboard.money(
                            paid ? s.paid : outstanding,
                          ),
                    status == DemoPaymentFilter.free
                        ? 'المبلغ'
                        : paid
                        ? 'المسدد'
                        : 'المتبقي',
                    fitValue: true,
                    foreground: foreground,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _subscriberColumn(
    String value,
    String subtitle, {
    required Color foreground,
    bool fitValue = false,
  }) {
    final valueText = Text(
      value,
      maxLines: 1,
      overflow: fitValue ? null : TextOverflow.ellipsis,
      style: TextStyle(
        color: foreground,
        fontSize: 13,
        fontWeight: FontWeight.w900,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (fitValue)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: valueText,
          )
        else
          valueText,
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: foreground,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _filterRow({required String label, required List<Widget> choices}) =>
      Semantics(
        label: label,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final choice in choices)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: choice,
                ),
            ],
          ),
        ),
      );

  Widget _filter(
    String label,
    bool selected,
    Color color,
    VoidCallback select,
  ) => ChoiceChip(
    selected: selected,
    showCheckmark: false,
    selectedColor: color,
    labelStyle: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.bold,
      color: selected ? Colors.white : null,
    ),
    label: Text(label),
    onSelected: (_) => select(),
  );

  Widget _subscribers() {
    final id = _selectedId;
    if (id != null) {
      final subscriber = _ledger.subscriber(id);
      if (_canRead(subscriber.cabinId)) return _subscriberDetail(subscriber);
    }
    final rows = _ledger
        .searchSubscribers(
          query: _query,
          payment: _payment,
          cabinId: _cabinFilter,
        )
        .where((subscriber) => _canRead(subscriber.cabinId))
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _search,
            decoration: InputDecoration(
              labelText: 'بحث بالاسم أو الهاتف أو الرقم',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'مسح البحث',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() {
                        _search.clear();
                        _query = '';
                      }),
                    ),
            ),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
        ),
        _filterRow(
          label: 'تصفية حسب الكابينة',
          choices: [
            _filter(
              'كل الكابينات',
              _cabinFilter == null,
              MoldatkTheme.cyan,
              () => setState(() => _cabinFilter = null),
            ),
            for (final cabin in _visibleCabins)
              _filter(
                cabin.name,
                _cabinFilter == cabin.id,
                MoldatkTheme.cyan,
                () => setState(() => _cabinFilter = cabin.id),
              ),
          ],
        ),
        _filterRow(
          label: 'تصفية حسب التسديد',
          choices: [
            for (final value in DemoPaymentFilter.values)
              _filter(
                _paymentLabel(value),
                _payment == value,
                MoldatkTheme.blue,
                () => setState(() => _payment = value),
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

  Widget _collectorReports(int id) {
    if (!_can(DemoCollectorPermission.reports)) return _subscribers();
    final report = _ledger.collectorReport(id);
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const ListTile(title: Text('التقارير الشهرية للكابينات المسندة')),
        ListTile(
          title: const Text('إجمالي الاستحقاق'),
          trailing: Text(LegacyOwnerDashboard.money(report.charges)),
        ),
        ListTile(
          title: const Text('إجمالي المسدد'),
          trailing: Text(LegacyOwnerDashboard.money(report.paid)),
        ),
        ListTile(
          title: const Text('إجمالي الديون'),
          trailing: Text(LegacyOwnerDashboard.money(report.outstanding)),
        ),
      ],
    );
  }

  void _openCollectorPayments() {
    if (_isOwner || !_can(DemoCollectorPermission.receipts)) return;
    final receipts = _ledger.receipts.reversed
        .where(
          (receipt) =>
              receipt.collectorId == _collectorId &&
              _canRead(_ledger.subscriber(receipt.subscriberId).cabinId),
        )
        .toList();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: const Text('سجل تسديداتي'),
            actions: const [OfflineConnectionButton()],
          ),
          body: receipts.isEmpty
              ? const Center(child: Text('ماكو تسديدات مسجّلة بهذا الحساب.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: receipts.length,
                  itemBuilder: (context, index) {
                    final receipt = receipts[index];
                    return MoldatkChoiceTile(
                      title: receipt.subscriberName,
                      icon: Icons.receipt_long_outlined,
                      subtitle:
                          '${LegacyOwnerDashboard.money(receipt.amount)}'
                          ' · ${receipt.issuedMonth}${receipt.reversed ? ' · ملغى' : ''}',
                      onTap: () => _openReceipt(receipt),
                    );
                  },
                ),
        ),
      ),
    );
  }

  List<DemoReceipt> get _ownerNotices => _ledger.receipts.reversed
      .where(
        (receipt) =>
            receipt.collectorId != null &&
            (receipt.method == DemoPaymentMethod.free ||
                receipt.method == DemoPaymentMethod.lump),
      )
      .toList();

  void _openOwnerNotices() {
    if (!_isOwner) return;
    final notices = _ownerNotices;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: const Text('تنبيهات الجباية'),
            actions: const [OfflineConnectionButton()],
          ),
          body: notices.isEmpty
              ? const Center(child: Text('ماكو تنبيهات جباية حالياً.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: notices.length,
                  itemBuilder: (context, index) {
                    final receipt = notices[index];
                    return MoldatkChoiceTile(
                      title:
                          '${receipt.method.label} · ${receipt.subscriberName}',
                      subtitle:
                          '${receipt.collectorName} · ${LegacyOwnerDashboard.money(receipt.amount)}'
                          '${receipt.reversed ? ' · ملغى' : ''}',
                      icon: Icons.notifications_outlined,
                      onTap: () => _openReceipt(receipt),
                    );
                  },
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = _isOwner ? _ledger.report : null;
    final generatorName = _ledger.generator.name;
    return Scaffold(
      key: const ValueKey('offline-owner-ready'),
      appBar: AppBar(
        titleSpacing: 14,
        toolbarHeight: 64,
        actions: [
          const OfflineConnectionButton(),
          if (_isOwner)
            IconButton(
              tooltip: 'تنبيهات الجباية',
              onPressed: _openOwnerNotices,
              icon: Badge(
                isLabelVisible: _ownerNotices.isNotEmpty,
                child: const Icon(Icons.notifications_outlined),
              ),
            ),
          if (!_isOwner && _can(DemoCollectorPermission.receipts))
            IconButton(
              tooltip: 'سجل تسديداتي',
              onPressed: _openCollectorPayments,
              icon: const Icon(Icons.receipt_long_outlined),
            ),
          if (widget.onExit != null)
            IconButton(
              tooltip: 'خروج إلى اختيار الحساب',
              onPressed: widget.onExit,
              icon: const Icon(Icons.logout),
            ),
        ],
        title: Row(
          children: [
            const MoldatkMark(size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'نظام مولدتك',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                  ),
                  Text(
                    widget.collector == null
                        ? (generatorName.isEmpty
                              ? 'مولدة تجريبية'
                              : generatorName)
                        : 'الجابي التجريبي · ${widget.collector!.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: LegacyOwnerNavigation(
        selected: _tab,
        onHome: _isOwner ? () => _select(LegacyOwnerTab.home) : null,
        onSubscribers: () => _select(LegacyOwnerTab.subscribers),
        onAdd: _can(DemoCollectorPermission.add) ? _add : null,
        onSettings: _can(DemoCollectorPermission.reports)
            ? () => _select(LegacyOwnerTab.settings)
            : null,
        onGenerator: _isOwner ? () => _select(LegacyOwnerTab.generator) : null,
      ),
      body: SafeArea(
        child: PreviewAdvertising(
          showBanner:
              _tab == LegacyOwnerTab.home ||
              (!_isOwner &&
                  _tab == LegacyOwnerTab.subscribers &&
                  _selectedId == null),
          child: switch (_tab) {
            LegacyOwnerTab.home => SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: LegacyOwnerDashboard(
                report: report,
                balance: _ledger.cashBalance,
                discount: _ledger.totalDiscount,
                onSubscribers: () => _select(LegacyOwnerTab.subscribers),
                onPaidSubscribers: () => _openFiltered(DemoPaymentFilter.paid),
                onOutstandingSubscribers: () =>
                    _openFiltered(DemoPaymentFilter.outstanding),
                onRefresh: () => setState(() {}),
                onCashbox: () =>
                    _select(LegacyOwnerTab.settings, cashbox: true),
                onAdd: _add,
                onPricing: () =>
                    _select(LegacyOwnerTab.settings, pricing: true),
              ),
            ),
            LegacyOwnerTab.subscribers => _subscribers(),
            LegacyOwnerTab.settings =>
              !_isOwner
                  ? _collectorReports(_collectorId!)
                  : OfflineDemoSettings(
                      key: ValueKey((_settingsCashbox, _settingsPricing)),
                      ledger: _ledger,
                      startInCashbox: _settingsCashbox,
                      startInPricing: _settingsPricing,
                      onOpenCollector: _openCollector,
                      onRestore: (ledger) {
                        _cabinFilter = null;
                        widget.onRestore!(ledger);
                      },
                      biometricEnabled: widget.biometricEnabled,
                      onConfigureBiometrics: widget.onConfigureBiometrics,
                      onLock: widget.onLock,
                      onChanged: () => setState(() {}),
                    ),
            LegacyOwnerTab.generator => ListView(
              padding: const EdgeInsets.all(14),
              children: const [LegacyGeneratorMonitor()],
            ),
            LegacyOwnerTab.add => const SizedBox.shrink(),
          },
        ),
      ),
    );
  }
}
