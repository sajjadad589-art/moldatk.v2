import 'dart:convert';

import '../../auth/domain/operator_account.dart';
import '../../payments/domain/payment_plan.dart';
import '../../reports/domain/monthly_report.dart';
import '../../settings/domain/month_activation_command.dart';
import 'offline_demo_preferences.dart';

enum DemoPaymentFilter {
  all,
  paid,
  partial,
  unpaid,
  outstanding,
  free,
  previousDebt,
}

typedef DemoTariff = ({int rate, int fixedFee});

enum DemoPaymentMethod {
  full('تسديد كامل'),
  free('مجاني'),
  lump('تسديد مقطوع'),
  partial('تسديد جزئي');

  const DemoPaymentMethod(this.label);
  final String label;
}

enum DemoCollectorPermission {
  collect,
  cancel,
  add,
  edit,
  exempt,
  receipts,
  reports,
}

class DemoCollector {
  DemoCollector(
    this.id,
    this.name,
    Set<int> cabins,
    Set<DemoCollectorPermission> permissions,
    this.active,
  ) : cabins = Set.unmodifiable(cabins),
      permissions = Set.unmodifiable(permissions);

  final int id;
  final String name;
  final Set<int> cabins;
  final Set<DemoCollectorPermission> permissions;
  final bool active;
}

/// Synthetic data; no network, credentials or production records.
class OfflineDemoLedger {
  static const month = '2026-11';
  static const rate = 10000;
  static const maxEvents = 5000;
  static const maxJournalBytes = 4 * 1024 * 1024;
  final _events = <Map<String, Object?>>[];
  void Function(String)? _persist;

  int get savedOperations => _events.length;

  String get journal => jsonEncode({'version': 1, 'events': _events});

  Iterable<(int, String)> get activity sync* {
    for (var i = _events.length - 1; i >= 0; i--) {
      yield (i + 1, _events[i]['op'] as String);
    }
  }

  OfflineDemoLedger restoreBackup(String source) {
    final next = OfflineDemoLedger.restore(OfflineDemoBackup.decode(source));
    final journal = next.journal;
    try {
      _persist?.call(journal);
    } on Exception {
      throw const FormatException('Demo backup could not be saved');
    }
    next._persist = _persist;
    _persist = (_) => throw const FormatException('Demo ledger was replaced');
    return next;
  }

  var _generator = const DemoGeneratorDetails();
  var _receiptTemplate = const DemoReceiptTemplate();

  DemoGeneratorDetails get generator => _generator;
  DemoReceiptTemplate get receiptTemplate => _receiptTemplate;

  void saveGenerator(DemoGeneratorDetails details) {
    final name = details.name.trim();
    final engine = details.engine.trim();
    final manager = details.manager.trim();
    final phone = details.phone.trim();
    if ([name, engine, manager].any((value) => value.length > 100) ||
        phone.length > 25 ||
        [
          details.kva,
          details.amperes,
          details.tankLiters,
        ].any((value) => value < 0 || value > 1000000) ||
        !details.litersPerHour.isFinite ||
        details.litersPerHour < 0 ||
        details.litersPerHour > 1000000) {
      throw const FormatException('Invalid generator settings');
    }
    _record({
      'op': 'generator',
      'name': name,
      'engine': engine,
      'kva': details.kva,
      'amperes': details.amperes,
      'tankLiters': details.tankLiters,
      'litersPerHour': details.litersPerHour,
      'manager': manager,
      'phone': phone,
    });
    _generator = DemoGeneratorDetails(
      name: name,
      engine: engine,
      kva: details.kva,
      amperes: details.amperes,
      tankLiters: details.tankLiters,
      litersPerHour: details.litersPerHour,
      manager: manager,
      phone: phone,
    );
  }

  void saveReceiptTemplate(DemoReceiptTemplate template) {
    final heading = template.heading.trim();
    final footer = template.footer.trim();
    final qrUrl = template.qrUrl.trim();
    if (heading.length > 80 ||
        footer.length > 160 ||
        (qrUrl.isNotEmpty && receiptPortalUri(qrUrl) == null) ||
        [
          template.subtitle,
          template.ownerPhone,
          template.address,
          template.qrCaption,
          template.thanks,
          template.systemFooter,
        ].any((value) => value.length > 160)) {
      throw const FormatException('Invalid receipt template');
    }
    _record({
      'op': 'receiptTemplate',
      'heading': heading,
      'footer': footer,
      'showCollector': template.showCollector,
      'showCabin': template.showCabin,
      'showTariff': template.showTariff,
      'subtitle': template.subtitle.trim(),
      'ownerPhone': template.ownerPhone.trim(),
      'address': template.address.trim(),
      'qrUrl': qrUrl,
      'qrCaption': template.qrCaption.trim(),
      'thanks': template.thanks.trim(),
      'systemFooter': template.systemFooter.trim(),
      'hidden': [
        for (final field in DemoReceiptField.values)
          if (template.hidden.contains(field)) field.name,
      ],
    });
    _receiptTemplate = DemoReceiptTemplate(
      heading: heading,
      footer: footer,
      showCollector: template.showCollector,
      showCabin: template.showCabin,
      showTariff: template.showTariff,
      subtitle: template.subtitle.trim(),
      ownerPhone: template.ownerPhone.trim(),
      address: template.address.trim(),
      qrUrl: qrUrl,
      qrCaption: template.qrCaption.trim(),
      thanks: template.thanks.trim(),
      systemFooter: template.systemFooter.trim(),
      hidden: Set.unmodifiable(template.hidden),
    );
  }

  void _record(Map<String, Object?> event) {
    if (_events.length >= maxEvents) {
      throw const FormatException('Demo storage limit reached');
    }
    if (_persist != null) {
      try {
        _persist!(
          jsonEncode({
            'version': 1,
            'events': [..._events, event],
          }),
        );
      } on Exception {
        throw const FormatException('Demo storage write failed');
      }
    }
    _events.add(event);
  }

  factory OfflineDemoLedger.restore(
    String source, {
    void Function(String)? persist,
  }) {
    if (source.length > maxJournalBytes) {
      throw const FormatException('Demo journal exceeds size limit');
    }
    final data = jsonDecode(source);
    if (data is! Map || data['version'] != 1 || data['events'] is! List) {
      throw const FormatException('Unsupported demo journal');
    }
    final events = data['events'] as List;
    if (events.length > maxEvents) {
      throw const FormatException('Demo journal exceeds event limit');
    }
    final ledger = OfflineDemoLedger();
    for (final event in events) {
      if (event is! Map) throw const FormatException('Invalid demo event');
      int number(String key) {
        final value = event[key];
        if (value is! int) throw const FormatException('Invalid demo number');
        return value;
      }

      String string(String key) {
        final value = event[key];
        if (value is! String) throw const FormatException('Invalid demo text');
        return value;
      }

      bool flag(String key) {
        final value = event[key];
        if (value is! bool) throw const FormatException('Invalid demo flag');
        return value;
      }

      final actor = event['collector'] == null ? null : number('collector');

      switch (event['op']) {
        case 'generator':
          final usage = event['litersPerHour'];
          if (usage is! num) throw const FormatException('Invalid fuel usage');
          ledger.saveGenerator(
            DemoGeneratorDetails(
              name: string('name'),
              engine: string('engine'),
              kva: number('kva'),
              amperes: number('amperes'),
              tankLiters: number('tankLiters'),
              litersPerHour: usage.toDouble(),
              manager: string('manager'),
              phone: string('phone'),
            ),
          );
        case 'receiptTemplate':
          final hidden = event['hidden'] ?? const [];
          if (hidden is! List ||
              hidden.any(
                (key) =>
                    !DemoReceiptField.values.any((field) => field.name == key),
              )) {
            throw const FormatException('Invalid receipt template fields');
          }
          const defaults = DemoReceiptTemplate();
          ledger.saveReceiptTemplate(
            DemoReceiptTemplate(
              heading: string('heading'),
              footer: string('footer'),
              showCollector: flag('showCollector'),
              showCabin: flag('showCabin'),
              showTariff: flag('showTariff'),
              subtitle: event.containsKey('subtitle') ? string('subtitle') : '',
              ownerPhone: event.containsKey('ownerPhone')
                  ? string('ownerPhone')
                  : '',
              address: event.containsKey('address') ? string('address') : '',
              qrUrl: event.containsKey('qrUrl') ? string('qrUrl') : '',
              qrCaption: event.containsKey('qrCaption')
                  ? string('qrCaption')
                  : defaults.qrCaption,
              thanks: event.containsKey('thanks')
                  ? string('thanks')
                  : defaults.thanks,
              systemFooter: event.containsKey('systemFooter')
                  ? string('systemFooter')
                  : defaults.systemFooter,
              hidden: DemoReceiptField.values
                  .where((field) => hidden.contains(field.name))
                  .toSet(),
            ),
          );
        case 'rate':
          ledger.setNewInvoiceRate(number('value'));
        case 'tierRate':
          ledger.setTierRate(string('tier'), number('value'));
        case 'monthlyTariff':
          ledger.saveMonthlyTariff(
            string('month'),
            string('tier'),
            rate: number('rate'),
            fixedFee: number('fixedFee'),
          );
        case 'prepareMonthlyTariff':
          ledger.prepareMonthlyTariff(string('month'));
        case 'applyActiveTariff':
          ledger.applyActiveTariff(
            string('month'),
            useSavedRates: event['useSavedRates'] == true,
          );
        case 'subscriptionType':
          ledger.saveSubscriptionType(
            tier: event['tier'] == null ? null : string('tier'),
            name: string('name'),
            rate: number('rate'),
            fixedFee: number('fixedFee'),
          );
        case 'collector':
          final cabins = event['cabins'];
          final permissions = event['permissions'];
          final active = event['active'];
          if (cabins is! List ||
              cabins.any((entry) => entry is! int) ||
              permissions is! List ||
              permissions.any(
                (entry) =>
                    !DemoCollectorPermission.values.any((p) => p.name == entry),
              ) ||
              active is! bool) {
            throw const FormatException('Invalid demo collector settings');
          }
          ledger.saveCollector(
            id: event['id'] == null ? null : number('id'),
            name: string('name'),
            cabins: cabins.cast<int>().toSet(),
            permissions: permissions
                .map(
                  (entry) =>
                      DemoCollectorPermission.values.byName(entry as String),
                )
                .toSet(),
            active: active,
          );
        case 'cabin':
          ledger.saveCabin(
            id: event['id'] == null ? null : number('id'),
            name: string('name'),
            capacity: number('capacity'),
          );
        case 'move':
          ledger.move(number('id'), number('cabin'));
        case 'reset':
          ledger.resetCashbox();
        case 'add':
          ledger.add(
            string('name'),
            number('amps'),
            cabinId: number('cabin'),
            tier: event.containsKey('tier') ? string('tier') : 'normal',
            collectorId: actor,
          );
        case 'rename':
          ledger.rename(number('id'), string('name'));
        case 'profile':
          ledger.editProfile(
            number('id'),
            string('name'),
            string('phone'),
            collectorId: actor,
          );
        case 'amperes':
          ledger.changeAmperes(number('id'), number('amps'));
        case 'discount':
          ledger.setDiscount(number('id'), number('halfAmps'));
        case 'exemption':
          if (event['value'] is! bool) {
            throw const FormatException('Invalid exemption');
          }
          ledger.setExemption(
            number('id'),
            event['value'] as bool,
            collectorId: actor,
          );
        case 'month':
          ledger.activateMonth(string('month'));
        case 'collect':
          final code = event['method'];
          final method = DemoPaymentMethod.values
              .where((method) => method.name == code)
              .firstOrNull;
          if (code != null && method == null) {
            throw const FormatException('Unknown payment method');
          }
          ledger.collect(
            number('id'),
            number('amount'),
            collectorId: actor,
            method: method,
            issuedAt: event.containsKey('issuedAt')
                ? DateTime.parse(string('issuedAt'))
                : null,
          );
        case 'reverse':
          ledger.reverse(number('id'), collectorId: actor);
        default:
          throw const FormatException('Unknown demo event');
      }
    }
    ledger._persist = persist;
    return ledger;
  }
  final _rows = <DemoSubscriber>[];
  final _history = <int, List<PayableInvoice>>{};
  String _activeMonth = month;
  int _closedMonths = 0;

  String get activeMonth => _activeMonth;
  String get nextMonth => MonthPreviewRequest.nextMonth(_activeMonth);

  final _monthlyTariffs = <String, Map<String, DemoTariff>>{};
  final _archivedTariffs = <String, Map<String, DemoTariff>>{};
  Map<String, DemoTariff>? _appliedTariffs;

  static bool _validTariffMonth(String month) =>
      RegExp(r'^[0-9]{4}-(0[1-9]|1[0-2])$').hasMatch(month) &&
      !month.startsWith('0000-');

  List<String> get tariffMonths => _monthlyTariffs.keys.toList()..sort();

  List<String> get billingMonths =>
      {_activeMonth, ..._monthlyTariffs.keys, ..._archivedTariffs.keys}.toList()
        ..sort();

  bool isArchivedMonth(String month) => _archivedTariffs.containsKey(month);

  bool hasMonthlyTariff(String month) => _monthlyTariffs.containsKey(month);

  bool isMonthlyTariffApplied(String month) =>
      month == activeMonth &&
      _appliedTariffs != null &&
      identical(_appliedTariffs, _monthlyTariffs[month]);

  Map<String, DemoTariff> tariffsFor(String month) =>
      _archivedTariffs[month] ?? _monthlyTariffs[month] ?? _defaultTariffs();

  void prepareMonthlyTariff(String month) {
    if (!_validTariffMonth(month) || month.compareTo(_activeMonth) <= 0) {
      throw const FormatException('Invalid new tariff month');
    }
    if (hasMonthlyTariff(month)) return;
    final prices = invoiceTariffs;
    _record({'op': 'prepareMonthlyTariff', 'month': month});
    _monthlyTariffs[month] = prices;
  }

  Map<String, DemoTariff> get invoiceTariffs =>
      _appliedTariffs ?? _defaultTariffs();

  Map<String, DemoTariff> _defaultTariffs() => Map.unmodifiable({
    for (final entry in newInvoiceRates.entries)
      entry.key: (rate: entry.value, fixedFee: fixedFeeFor(entry.key)),
  });

  void saveMonthlyTariff(
    String month,
    String tier, {
    required int rate,
    required int fixedFee,
  }) {
    if (!_validTariffMonth(month) ||
        !_tierLabels.containsKey(tier) ||
        rate < 1 ||
        rate > 1000000 ||
        fixedFee < 0 ||
        fixedFee > 1000000) {
      throw const FormatException('Invalid monthly tariff');
    }
    final price = (rate: rate, fixedFee: fixedFee);
    final current = _monthlyTariffs[month];
    if (current?[tier] == price) return;
    final updated = {...tariffsFor(month), tier: price};
    _record({
      'op': 'monthlyTariff',
      'month': month,
      'tier': tier,
      'rate': rate,
      'fixedFee': fixedFee,
    });
    _monthlyTariffs[month] = Map.unmodifiable(updated);
  }

  bool get hasUnappliedSavedRates {
    final saved = _defaultTariffs();
    final applied = _appliedTariffs;
    if (applied != null) {
      return saved.length != applied.length ||
          saved.entries.any((entry) => applied[entry.key] != entry.value);
    }
    return _rows.any(
      (subscriber) =>
          saved[subscriber.tier] !=
          (rate: subscriber.invoiceRate, fixedFee: subscriber.fixedFee),
    );
  }

  Map<int, DemoSubscriber> _activeTariffChanges(
    String target,
    Map<String, DemoTariff>? prices,
  ) {
    if (target != _activeMonth || prices == null) {
      throw const FormatException('No saved active tariff');
    }
    final protected = {
      for (final receipt in _receipts)
        if (receipt.issuedMonth == target) receipt.subscriberId,
    };
    final result = <int, DemoSubscriber>{};
    for (var i = 0; i < _rows.length; i++) {
      final subscriber = _rows[i];
      if (subscriber.paid > 0 || protected.contains(subscriber.id)) {
        continue;
      }
      final price = prices[subscriber.tier];
      if (price == null && subscriber.exempted) continue;
      if (price == null ||
          (price.rate * subscriber.discountHalfAmperes).isOdd) {
        throw const FormatException('Review active tariff and discounts');
      }
      if (price.rate == subscriber.invoiceRate &&
          price.fixedFee == subscriber.fixedFee) {
        continue;
      }
      result[i] = subscriber.copyWith(
        invoiceRate: price.rate,
        fixedFee: price.fixedFee,
      );
    }
    return result;
  }

  ({int count, int before, int after}) previewActiveTariff(
    String target, {
    bool useSavedRates = false,
  }) {
    final prices = useSavedRates ? _defaultTariffs() : _monthlyTariffs[target];
    final changes = _activeTariffChanges(target, prices);
    final before = report.charges;
    final difference = changes.entries.fold<int>(
      0,
      (sum, change) => sum + change.value.charge - _rows[change.key].charge,
    );
    return (
      count: changes.values.where((subscriber) => !subscriber.exempted).length,
      before: before,
      after: before + difference,
    );
  }

  void applyActiveTariff(
    String target, {
    int? expectedOperations,
    bool useSavedRates = false,
  }) {
    if (expectedOperations != null && expectedOperations != savedOperations) {
      throw const FormatException('Active tariff preview is stale');
    }
    final prices = useSavedRates ? _defaultTariffs() : _monthlyTariffs[target];
    final changes = _activeTariffChanges(target, prices);
    if (!useSavedRates && changes.isEmpty && isMonthlyTariffApplied(target)) {
      return;
    }
    _record({
      'op': 'applyActiveTariff',
      'month': target,
      if (useSavedRates) 'useSavedRates': true,
    });
    for (final change in changes.entries) {
      _rows[change.key] = change.value;
    }
    if (useSavedRates) _monthlyTariffs[target] = prices!;
    _appliedTariffs = prices;
  }

  PayableInvoice _currentInvoice(DemoSubscriber s) => PayableInvoice(
    id: 'invoice-${s.id}-$_activeMonth',
    month: _activeMonth,
    status: s.status,
    total: s.charge,
    paid: s.paid,
    remaining: s.remaining,
  );

  List<PayableInvoice> invoicesFor(int id) =>
      List.unmodifiable([...?_history[id], _currentInvoice(subscriber(id))]);

  Iterable<(DemoSubscriber, PayableInvoice)> invoicesForMonth(
    String month,
  ) sync* {
    for (final subscriber in _rows) {
      final invoice = month == _activeMonth
          ? _currentInvoice(subscriber)
          : _history[subscriber.id]
                ?.where((entry) => entry.month == month)
                .firstOrNull;
      if (invoice != null) yield (subscriber, invoice);
    }
  }

  List<DemoInvoiceTotals> get invoiceMonths {
    final groups = <String, List<PayableInvoice>>{};
    for (final s in _rows) {
      for (final i in invoicesFor(s.id)) {
        (groups[i.month] ??= []).add(i);
      }
    }
    final months = groups.keys.toList()..sort();
    return List.unmodifiable([
      for (final month in months)
        DemoInvoiceTotals.fromInvoices(month, groups[month]!),
    ]);
  }

  List<DemoInvoiceTotals> get invoiceYears {
    final groups = <String, List<PayableInvoice>>{};
    for (final s in _rows) {
      for (final i in invoicesFor(s.id)) {
        (groups[i.month.substring(0, 4)] ??= []).add(i);
      }
    }
    final years = groups.keys.toList()..sort();
    return List.unmodifiable([
      for (final year in years)
        DemoInvoiceTotals.fromInvoices(year, groups[year]!),
    ]);
  }

  int previousDebt(int id) =>
      (_history[id] ?? []).fold(0, (sum, i) => sum + i.remaining);

  Iterable<PayableInvoice> previousDebtInvoices(int id) =>
      (_history[id] ?? const <PayableInvoice>[]).reversed.where(
        (invoice) => invoice.remaining > 0,
      );

  int outstandingFor(DemoSubscriber s) => previousDebt(s.id) + s.remaining;

  bool isFree(DemoSubscriber s) =>
      s.exempted || (s.freeThisMonth && previousDebt(s.id) == 0);

  String billingStatus(DemoSubscriber s) => isFree(s)
      ? 'free'
      : outstandingFor(s) == 0
      ? 'paid'
      : s.paid > 0
      ? 'partial'
      : 'unpaid';

  String subscriberPaymentStatus(DemoSubscriber subscriber) {
    final status = billingStatus(subscriber);
    return status == 'unpaid' &&
            _activePartialPayments.containsKey(subscriber.id)
        ? 'partial'
        : status;
  }

  final _activePartialPayments = <int, int>{};
  final _receipts = <DemoReceipt>[];
  final _beforeSpecial = <int, List<PayableInvoice>>{};
  final _collectors = <int, DemoCollector>{};
  List<DemoCollector> get collectors => List.unmodifiable(_collectors.values);

  bool collectorCan(int id, DemoCollectorPermission permission, {int? cabin}) {
    final collector = _collectors[id];
    return collector != null &&
        collector.active &&
        collector.permissions.contains(permission) &&
        (cabin == null || collector.cabins.contains(cabin));
  }

  Set<int> collectorCabins(int id) {
    final collector = _collectors[id];
    return collector == null || !collector.active ? const {} : collector.cabins;
  }

  void _requireCollector(
    int? id,
    DemoCollectorPermission permission,
    int cabin,
  ) {
    if (id != null && !collectorCan(id, permission, cabin: cabin)) {
      throw const FormatException('Demo collector permission denied');
    }
  }

  void saveCollector({
    int? id,
    required String name,
    required Set<int> cabins,
    required Set<DemoCollectorPermission> permissions,
    required bool active,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty ||
        trimmed.length > 60 ||
        cabins.isEmpty ||
        cabins.any((id) => !_cabins.any((cabin) => cabin.id == id)) ||
        (id == null && _collectors.length >= 30) ||
        (id != null && !_collectors.containsKey(id)) ||
        _collectors.values.any(
          (collector) =>
              collector.id != id &&
              collector.name.toLowerCase() == trimmed.toLowerCase(),
        )) {
      throw const FormatException('Invalid demo collector settings');
    }
    _record({
      'op': 'collector',
      'id': id,
      'name': trimmed,
      'cabins': cabins.toList()..sort(),
      'permissions': permissions.map((permission) => permission.name).toList()
        ..sort(),
      'active': active,
    });
    final key = id ?? _collectors.length + 1;
    _collectors[key] = DemoCollector(key, trimmed, cabins, permissions, active);
  }

  final _cabins = <DemoCabin>[
    const DemoCabin(1, 'كابينة 1', 500),
    const DemoCabin(2, 'كابينة 2', 500),
    const DemoCabin(3, 'كابينة 3', 500),
  ];
  final _withdrawals = <int>[];
  int _newInvoiceRate = rate;
  final _tierRates = <String, int>{};
  final _tierFees = <String, int>{};

  final _tierLabels = <String, String>{
    'normal': 'نهاري',
    'commercial': 'محلات',
    'golden': 'ذهبي',
  };
  Map<String, String> get tierLabels => Map.unmodifiable(_tierLabels);
  int fixedFeeFor(String tier) => _tierFees[tier] ?? 0;

  Map<String, int> get newInvoiceRates =>
      Map.unmodifiable({'normal': _newInvoiceRate, ..._tierRates});

  void setTierRate(String tier, int value) {
    if (!_tierLabels.containsKey(tier) || value < 1 || value > 1000000) {
      throw const FormatException('Invalid demo tier rate');
    }
    if (tier == 'normal') {
      setNewInvoiceRate(value);
      return;
    }
    _record({'op': 'tierRate', 'tier': tier, 'value': value});
    _tierRates[tier] = value;
  }

  void saveSubscriptionType({
    String? tier,
    required String name,
    required int rate,
    required int fixedFee,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty ||
        trimmed.length > 60 ||
        rate < 1 ||
        rate > 1000000 ||
        fixedFee < 0 ||
        fixedFee > 1000000 ||
        (tier == null && _tierLabels.length >= 50) ||
        (tier != null && !_tierLabels.containsKey(tier)) ||
        _tierLabels.entries.any(
          (entry) =>
              entry.key != tier &&
              entry.value.toLowerCase() == trimmed.toLowerCase(),
        )) {
      throw const FormatException(
        'Invalid or duplicate demo subscription type',
      );
    }
    final key = tier ?? 'custom-${_tierLabels.length - 2}';
    if (_tierLabels[key] == trimmed &&
        newInvoiceRates[key] == rate &&
        fixedFeeFor(key) == fixedFee) {
      return;
    }
    _record({
      'op': 'subscriptionType',
      'tier': tier,
      'name': trimmed,
      'rate': rate,
      'fixedFee': fixedFee,
    });
    _tierLabels[key] = trimmed;
    _tierFees[key] = fixedFee;
    if (key == 'normal') {
      _newInvoiceRate = rate;
    } else {
      _tierRates[key] = rate;
    }
  }

  int _lastResetReceiptId = 0;

  int get newInvoiceRate => _newInvoiceRate;
  List<DemoCabin> get cabins => List.unmodifiable(_cabins);
  List<int> get withdrawals => List.unmodifiable(_withdrawals);
  int get withdrawn => _withdrawals.fold(0, (sum, amount) => sum + amount);
  int get cashBalance =>
      _rows.fold<int>(0, (sum, s) => sum + s.paid) +
      _history.values
          .expand((items) => items)
          .fold<int>(0, (sum, i) => sum + i.paid) -
      withdrawn;

  int cabinLoad(int id) =>
      _rows.where((s) => s.cabinId == id).fold(0, (sum, s) => sum + s.amperes);

  DemoCabin cabin(int id) => _cabins.singleWhere((c) => c.id == id);

  void setNewInvoiceRate(int value) {
    if (value < 1 || value > 1000000) {
      throw const FormatException('Invalid demo tariff');
    }
    _record({'op': 'rate', 'value': value});
    _newInvoiceRate = value;
  }

  void saveCabin({int? id, required String name, required int capacity}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty ||
        trimmed.length > 100 ||
        capacity < 1 ||
        capacity > 10000 ||
        _cabins.any((c) => c.id != id && c.name == trimmed)) {
      throw const FormatException('Invalid demo cabin');
    }
    if (id == null) {
      _record({
        'op': 'cabin',
        'id': null,
        'name': trimmed,
        'capacity': capacity,
      });
      _cabins.add(DemoCabin(_cabins.length + 1, trimmed, capacity));
      return;
    }
    final index = _cabins.indexWhere((c) => c.id == id);
    if (index < 0 || capacity < cabinLoad(id)) {
      throw const FormatException('Invalid demo capacity');
    }
    _record({'op': 'cabin', 'id': id, 'name': trimmed, 'capacity': capacity});
    _cabins[index] = DemoCabin(id, trimmed, capacity);
  }

  void move(int subscriberId, int cabinId) {
    final index = _rows.indexWhere((s) => s.id == subscriberId);
    if (index < 0 || !_cabins.any((c) => c.id == cabinId)) {
      throw const FormatException('Unknown demo subscriber or cabin');
    }
    final s = _rows[index];
    if (s.cabinId == cabinId) return;
    if (cabinLoad(cabinId) + s.amperes > cabin(cabinId).capacity) {
      throw const FormatException('Demo cabin capacity exceeded');
    }
    _record({'op': 'move', 'id': subscriberId, 'cabin': cabinId});
    _rows[index] = s.copyWith(cabinId: cabinId);
  }

  void resetCashbox() {
    final balance = cashBalance;
    if (balance <= 0) throw const FormatException('Empty demo cashbox');
    _record({'op': 'reset'});
    _withdrawals.add(balance);
    _lastResetReceiptId = _receipts.length;
  }

  bool canReverse(DemoReceipt receipt) =>
      !receipt.reversed &&
      receipt.id > _lastResetReceiptId &&
      receipt.amount <= cashBalance &&
      (!_beforeSpecial.containsKey(receipt.id) ||
          receipt.issuedMonth == _activeMonth) &&
      !_receipts.any(
        (later) =>
            later.id > receipt.id &&
            later.subscriberId == receipt.subscriberId &&
            !later.reversed &&
            (_beforeSpecial.containsKey(later.id) ||
                _beforeSpecial.containsKey(receipt.id)),
      );

  List<DemoReceipt> get receipts => List.unmodifiable(_receipts);

  DemoSubscriber subscriber(int id) => _rows.singleWhere((s) => s.id == id);

  OfflineDemoLedger({void Function(String)? persist}) : _persist = persist {
    for (var i = 1; i <= 120; i++) {
      _rows.add(
        DemoSubscriber(
          id: i,
          name: 'مشترك تجريبي $i',
          amperes: 5,
          paid: i <= 84 ? 50000 : 0,
          cabinId: (i - 1) % 3 + 1,
        ),
      );
    }
  }

  List<DemoSubscriber> get subscribers => List.unmodifiable(_rows);

  List<DemoSubscriber> searchSubscribers({
    String query = '',
    DemoPaymentFilter payment = DemoPaymentFilter.all,
    int? cabinId,
  }) {
    String normalize(String value) => String.fromCharCodes(
      value.trim().toLowerCase().runes.map((digit) {
        if (digit >= 0x0660 && digit <= 0x0669) return digit - 0x0660 + 48;
        if (digit >= 0x06f0 && digit <= 0x06f9) return digit - 0x06f0 + 48;
        return digit;
      }),
    );
    final term = normalize(query);
    return List.unmodifiable(
      _rows.where((s) {
        if (cabinId != null && s.cabinId != cabinId) return false;
        if (!normalize(s.name).contains(term) &&
            !normalize(s.phone).contains(term) &&
            s.id.toString() != term) {
          return false;
        }
        return switch (payment) {
          DemoPaymentFilter.all => true,
          DemoPaymentFilter.paid => subscriberPaymentStatus(s) == 'paid',
          DemoPaymentFilter.partial => subscriberPaymentStatus(s) == 'partial',
          DemoPaymentFilter.unpaid => subscriberPaymentStatus(s) == 'unpaid',
          DemoPaymentFilter.outstanding => outstandingFor(s) > 0,
          DemoPaymentFilter.free => isFree(s),
          DemoPaymentFilter.previousDebt => previousDebt(s.id) > 0,
        };
      }),
    );
  }

  MonthlyReport get report => _reportFor(_rows);

  MonthlyReport collectorReport(int id) {
    if (!collectorCan(id, DemoCollectorPermission.reports)) {
      throw const FormatException('Collector report permission denied');
    }
    final assigned = collectorCabins(id);
    return _reportFor(
      _rows.where((subscriber) => assigned.contains(subscriber.cabinId)),
    );
  }

  MonthlyReport _reportFor(Iterable<DemoSubscriber> subscribers) =>
      MonthlyReport.aggregate(
        account: OperatorAccount.fromJson({
          'userId': 'fixture-owner',
          'generatorId': 'fixture-generator',
          'generatorName': 'مولدة تجريبية',
          'role': 'generator_admin',
        }),
        month: _activeMonth,
        rows: [
          for (final s in subscribers)
            {
              'id': 'invoice-${s.id}',
              'subscriber_id': 'subscriber-${s.id}',
              'generator_id': 'fixture-generator',
              'month_id': _activeMonth,
              'is_exempted': isFree(s),
              'amperes': s.amperes,
              'month_charge': s.charge,
              'carried_debt': previousDebt(s.id),
              'paid_amount': s.paid,
              'remaining_amount': outstandingFor(s),
              'status': billingStatus(s),
            },
        ],
      );

  void add(
    String name,
    int amperes, {
    int cabinId = 1,
    String tier = 'normal',
    int? collectorId,
  }) {
    _requireCollector(collectorId, DemoCollectorPermission.add, cabinId);
    final trimmed = name.trim();
    final price = invoiceTariffs[tier];
    if (trimmed.isEmpty ||
        trimmed.length > 100 ||
        price == null ||
        amperes < 1 ||
        amperes > 100 ||
        _rows.length >= 1000 ||
        !_cabins.any((c) => c.id == cabinId) ||
        cabinLoad(cabinId) + amperes > cabin(cabinId).capacity) {
      throw const FormatException('Invalid demo subscriber');
    }
    _record({
      'op': 'add',
      'name': trimmed,
      'amps': amperes,
      'cabin': cabinId,
      if (tier != 'normal') 'tier': tier,
      'collector': ?collectorId,
    });
    _rows.add(
      DemoSubscriber(
        id: _rows.length + 1,
        name: trimmed,
        amperes: amperes,
        paid: 0,
        cabinId: cabinId,
        invoiceRate: price.rate,
        fixedFee: price.fixedFee,
        tier: tier,
      ),
    );
  }

  void rename(int id, String name) {
    final index = _rows.indexWhere((s) => s.id == id);
    final trimmed = name.trim();
    if (index < 0 || trimmed.isEmpty || trimmed.length > 100) {
      throw const FormatException('Invalid demo profile');
    }
    final s = _rows[index];
    _record({'op': 'rename', 'id': id, 'name': trimmed});
    _rows[index] = s.copyWith(name: trimmed);
  }

  void editProfile(int id, String name, String phone, {int? collectorId}) {
    final index = _rows.indexWhere((s) => s.id == id);
    final trimmed = name.trim();
    final number = phone.trim();
    if (index < 0 ||
        trimmed.isEmpty ||
        trimmed.length > 100 ||
        number.runes.length > 40) {
      throw const FormatException('Invalid demo profile');
    }
    final s = _rows[index];
    _requireCollector(collectorId, DemoCollectorPermission.edit, s.cabinId);
    if (s.name == trimmed && s.phone == number) return;
    _record({
      'op': 'profile',
      'id': id,
      'name': trimmed,
      'phone': number,
      'collector': ?collectorId,
    });
    _rows[index] = s.copyWith(name: trimmed, phone: number);
  }

  bool canChangeAmperes(DemoSubscriber s) =>
      s.paid == 0 && !_receipts.any((r) => r.subscriberId == s.id);

  int previewAmperes(int id, int amperes) {
    final s = subscriber(id);
    if (!canChangeAmperes(s) ||
        amperes < 1 ||
        amperes > 100 ||
        s.discountHalfAmperes >= amperes * 2 ||
        cabinLoad(s.cabinId) - s.amperes + amperes >
            cabin(s.cabinId).capacity) {
      throw const FormatException('Demo amperage change requires review');
    }
    return s.exempted ? 0 : amperes * s.invoiceRate + s.fixedFee - s.discount;
  }

  void changeAmperes(int id, int amperes) {
    final index = _rows.indexWhere((s) => s.id == id);
    if (index < 0) throw const FormatException('Unknown demo subscriber');
    previewAmperes(id, amperes);
    final s = _rows[index];
    if (s.amperes == amperes) return;
    _record({'op': 'amperes', 'id': id, 'amps': amperes});
    _rows[index] = s.copyWith(amperes: amperes);
  }

  int get totalDiscount => _rows.fold(0, (sum, s) => sum + s.discount);

  DemoMonthPreview previewNextMonth() => previewMonth(nextMonth);

  DemoMonthPreview previewMonth(String target) {
    if (!_validTariffMonth(target) ||
        target.compareTo(_activeMonth) <= 0 ||
        (target != nextMonth && !hasMonthlyTariff(target))) {
      throw const FormatException('Invalid demo month for billing');
    }
    final prices = tariffsFor(target);
    var charges = 0;
    var discounts = 0;
    var free = 0;
    for (final s in _rows) {
      if (s.exempted) {
        free++;
        continue;
      }
      final price = prices[s.tier];
      if (price == null) {
        throw const FormatException('Missing next-month tariff');
      }
      final numerator = price.rate * s.discountHalfAmperes;
      if (numerator.isOdd) {
        throw const FormatException('Fractional next-month discount');
      }
      final discount = numerator ~/ 2;
      final charge = price.rate * s.amperes + price.fixedFee - discount;
      if (charge <= 0) {
        throw const FormatException('Zero charge requires review');
      }
      charges += charge;
      discounts += discount;
    }
    return DemoMonthPreview(
      month: target,
      invoices: _rows.length,
      exempted: free,
      charges: charges,
      discounts: discounts,
      carried: report.outstanding,
    );
  }

  void activateNextMonth(String target, {int? expectedOperations}) {
    if (target != nextMonth) {
      throw const FormatException('Invalid next demo month');
    }
    activateMonth(target, expectedOperations: expectedOperations);
  }

  void activateMonth(String target, {int? expectedOperations}) {
    if (_closedMonths >= 24 ||
        (expectedOperations != null && expectedOperations != savedOperations)) {
      throw const FormatException('Stale or invalid demo month');
    }
    previewMonth(target);
    final prices = tariffsFor(target);
    final next = [
      for (final s in _rows)
        s.copyWith(
          paid: 0,
          waived: 0,
          freeThisMonth: false,
          invoiceRate: prices[s.tier]?.rate ?? s.invoiceRate,
          fixedFee: prices[s.tier]?.fixedFee ?? s.fixedFee,
        ),
    ];
    _record({'op': 'month', 'month': target});
    final issuedPrices = <String, DemoTariff>{};
    for (final subscriber in _rows) {
      issuedPrices.putIfAbsent(
        subscriber.tier,
        () => (rate: subscriber.invoiceRate, fixedFee: subscriber.fixedFee),
      );
    }
    _archivedTariffs[_activeMonth] =
        _appliedTariffs ??
        Map.unmodifiable({..._defaultTariffs(), ...issuedPrices});
    for (final s in _rows) {
      (_history[s.id] ??= []).add(_currentInvoice(s));
    }
    _rows
      ..clear()
      ..addAll(next);
    _activeMonth = target;
    _activePartialPayments.clear();
    _appliedTariffs = hasMonthlyTariff(target) ? prices : null;
    _closedMonths++;
  }

  int previewDiscount(int id, int halfAmps) {
    final s = subscriber(id);
    final numerator = halfAmps * s.invoiceRate;
    if (!canChangeAmperes(s) ||
        s.exempted ||
        halfAmps < 0 ||
        halfAmps >= s.amperes * 2 ||
        numerator.isOdd) {
      throw const FormatException('Invalid demo discount');
    }
    return s.amperes * s.invoiceRate + s.fixedFee - numerator ~/ 2;
  }

  void setDiscount(int id, int halfAmps) {
    previewDiscount(id, halfAmps);
    final index = _rows.indexWhere((s) => s.id == id);
    final s = _rows[index];
    if (s.discountHalfAmperes == halfAmps) return;
    _record({'op': 'discount', 'id': id, 'halfAmps': halfAmps});
    _rows[index] = s.copyWith(discountHalfAmperes: halfAmps);
  }

  void setExemption(int id, bool value, {int? collectorId}) {
    final index = _rows.indexWhere((s) => s.id == id);
    if (index < 0) throw const FormatException('Unknown demo subscriber');
    final s = _rows[index];
    _requireCollector(collectorId, DemoCollectorPermission.exempt, s.cabinId);
    if (!canChangeAmperes(s) ||
        s.discountHalfAmperes != 0 ||
        previousDebt(id) != 0) {
      throw const FormatException('Demo exemption requires review');
    }
    if (s.exempted == value) return;
    _record({
      'op': 'exemption',
      'id': id,
      'value': value,
      'collector': ?collectorId,
    });
    _rows[index] = s.copyWith(exempted: value);
  }

  PayableInvoice _withPayment(PayableInvoice i, int paid) {
    if (paid < 0 || paid > i.total || i.status == 'free') {
      throw const FormatException('Invalid demo invoice payment');
    }
    return PayableInvoice(
      id: i.id,
      month: i.month,
      status: paid == i.total
          ? 'paid'
          : paid > 0
          ? 'partial'
          : 'unpaid',
      total: i.total,
      paid: paid,
      remaining: i.total - paid,
    );
  }

  void _applyInvoices(int row, List<PayableInvoice> invoices) {
    final s = _rows[row];
    _history[s.id] = invoices.where((i) => i.month != _activeMonth).toList();
    final current = invoices.singleWhere((i) => i.month == _activeMonth);
    _rows[row] = s.copyWith(
      paid: current.paid,
      waived: s.exempted ? 0 : s.grossCharge - current.total,
      freeThisMonth: !s.exempted && current.status == 'free',
    );
  }

  void reverse(int receiptId, {int? collectorId}) {
    final index = _receipts.indexWhere((r) => r.id == receiptId);
    if (index < 0 || !canReverse(_receipts[index])) {
      throw const FormatException('Invalid demo receipt');
    }
    final receipt = _receipts[index];
    _requireCollector(
      collectorId,
      DemoCollectorPermission.cancel,
      subscriber(receipt.subscriberId).cabinId,
    );
    final row = _rows.indexWhere((s) => s.id == receipt.subscriberId);
    if (row < 0) throw const FormatException('Unknown demo subscriber');
    final original = _beforeSpecial[receipt.id];
    final invoices = original ?? invoicesFor(receipt.subscriberId).toList();
    for (final allocation
        in original == null
            ? receipt.allocations
            : const <PaymentAllocation>[]) {
      final i = invoices.indexWhere((v) => v.id == allocation.invoiceId);
      if (i < 0) throw const FormatException('Missing receipt invoice');
      invoices[i] = _withPayment(
        invoices[i],
        invoices[i].paid - allocation.amount,
      );
    }
    _record({'op': 'reverse', 'id': receiptId, 'collector': ?collectorId});
    _applyInvoices(row, invoices);
    _receipts[index] = receipt.markReversed();
    if (receipt.method == DemoPaymentMethod.partial &&
        receipt.issuedMonth == _activeMonth) {
      _activePartialPayments.update(receipt.subscriberId, (count) => count - 1);
      if (_activePartialPayments[receipt.subscriberId] == 0) {
        _activePartialPayments.remove(receipt.subscriberId);
      }
    }
  }

  DemoReceipt collect(
    int id,
    int amount, {
    int? collectorId,
    DemoPaymentMethod? method,
    DateTime? issuedAt,
  }) {
    final index = _rows.indexWhere((s) => s.id == id);
    if (index < 0) throw const FormatException('Unknown demo subscriber');
    final s = _rows[index];
    _requireCollector(collectorId, DemoCollectorPermission.collect, s.cabinId);
    final debt = outstandingFor(s);
    final type =
        method ??
        (amount == debt ? DemoPaymentMethod.full : DemoPaymentMethod.partial);
    if (debt <= 0 ||
        (type == DemoPaymentMethod.full && amount != debt) ||
        (type == DemoPaymentMethod.partial &&
            (amount <= 0 || amount >= debt)) ||
        (type == DemoPaymentMethod.lump && (amount <= 0 || amount > debt))) {
      throw const FormatException('Invalid payment method amount');
    }
    final original = invoicesFor(id);
    final invoices = original.toList();
    if (type == DemoPaymentMethod.free) {
      _requireCollector(collectorId, DemoCollectorPermission.exempt, s.cabinId);
      if (amount != 0 || s.paid != 0 || s.charge == 0) {
        throw const FormatException('Cannot exempt the current invoice');
      }
    }
    final plan = amount == 0
        ? null
        : PaymentPlan.calculate(
            activeMonth: _activeMonth,
            amount: amount,
            recordedOutstanding: debt,
            completeHistory: true,
            hasActiveTariff: true,
            invoices: invoices,
          );
    for (final allocation in plan?.allocations ?? const <PaymentAllocation>[]) {
      final i = invoices.indexWhere((v) => v.id == allocation.invoiceId);
      invoices[i] = _withPayment(invoices[i], allocation.paidAfter);
    }
    if (type == DemoPaymentMethod.free || type == DemoPaymentMethod.lump) {
      for (var i = 0; i < invoices.length; i++) {
        final invoice = invoices[i];
        if (invoice.remaining == 0 ||
            (type == DemoPaymentMethod.free && invoice.month != _activeMonth)) {
          continue;
        }
        invoices[i] = PayableInvoice(
          id: invoice.id,
          month: invoice.month,
          status: type == DemoPaymentMethod.free ? 'free' : 'paid',
          total: invoice.paid,
          paid: invoice.paid,
          remaining: 0,
        );
      }
    }
    final after = invoices.fold<int>(
      0,
      (sum, invoice) => sum + invoice.remaining,
    );
    final receipt = DemoReceipt(
      id: _receipts.length + 1,
      subscriberId: id,
      amount: amount,
      subscriberName: s.name,
      subscriberPhone: s.phone,
      cabinName: cabin(s.cabinId).name,
      amperes: s.amperes,
      invoiceRate: s.invoiceRate,
      fixedFee: s.fixedFee,
      charge: s.charge,
      previousDebtBefore: previousDebt(id),
      debtBefore: debt,
      debtAfter: after,
      issuedMonth: _activeMonth,
      issuedAt: issuedAt,
      collectorName: _collectors[collectorId]?.name,
      collectorId: collectorId,
      allocations: plan?.allocations ?? const [],
      method: type,
    );
    _record({
      'op': 'collect',
      'id': id,
      'amount': amount,
      if (method != null) 'method': method.name,
      if (issuedAt != null) 'issuedAt': issuedAt.toUtc().toIso8601String(),
      'collector': ?collectorId,
    });
    _applyInvoices(index, invoices);
    if (type == DemoPaymentMethod.free || type == DemoPaymentMethod.lump) {
      _beforeSpecial[receipt.id] = original;
    }
    _receipts.add(receipt);
    if (type == DemoPaymentMethod.partial) {
      _activePartialPayments.update(
        id,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    return receipt;
  }
}

class DemoSubscriber {
  const DemoSubscriber({
    required this.id,
    required this.name,
    required this.amperes,
    required this.paid,
    this.phone = '',
    this.discountHalfAmperes = 0,
    this.exempted = false,
    this.waived = 0,
    this.freeThisMonth = false,
    this.tier = 'normal',
    this.cabinId = 1,
    this.invoiceRate = OfflineDemoLedger.rate,
    this.fixedFee = 0,
  });

  final int id;
  final String name;
  final int amperes;
  final int paid;
  final String phone;
  final int discountHalfAmperes;
  final bool exempted;
  final int waived;
  final bool freeThisMonth;
  final String tier;

  final int cabinId;
  final int invoiceRate;
  final int fixedFee;

  DemoSubscriber copyWith({
    String? name,
    String? phone,
    int? paid,
    int? amperes,
    int? discountHalfAmperes,
    bool? exempted,
    int? waived,
    bool? freeThisMonth,
    int? cabinId,
    int? invoiceRate,
    int? fixedFee,
  }) => DemoSubscriber(
    id: id,
    name: name ?? this.name,
    amperes: amperes ?? this.amperes,
    paid: paid ?? this.paid,
    phone: phone ?? this.phone,
    discountHalfAmperes: discountHalfAmperes ?? this.discountHalfAmperes,
    exempted: exempted ?? this.exempted,
    waived: waived ?? this.waived,
    freeThisMonth: freeThisMonth ?? this.freeThisMonth,
    tier: tier,
    cabinId: cabinId ?? this.cabinId,
    invoiceRate: invoiceRate ?? this.invoiceRate,
    fixedFee: fixedFee ?? this.fixedFee,
  );

  int get discount => discountHalfAmperes * invoiceRate ~/ 2;
  int get grossCharge => amperes * invoiceRate + fixedFee - discount;
  int get charge => exempted ? 0 : grossCharge - waived;
  int get remaining => charge - paid;
  String get status => exempted || freeThisMonth
      ? 'free'
      : remaining == 0
      ? 'paid'
      : paid > 0
      ? 'partial'
      : 'unpaid';
}

class DemoReceipt {
  const DemoReceipt({
    required this.id,
    required this.subscriberId,
    required this.amount,
    required this.subscriberName,
    this.subscriberPhone = '',
    required this.cabinName,
    required this.amperes,
    required this.invoiceRate,
    required this.charge,
    required this.debtBefore,
    required this.debtAfter,
    this.issuedMonth = OfflineDemoLedger.month,
    this.issuedAt,
    this.previousDebtBefore,
    this.fixedFee = 0,
    this.collectorName,
    this.collectorId,
    this.method = DemoPaymentMethod.full,
    this.allocations = const [],
    this.reversed = false,
  });

  final int id;
  final int subscriberId;
  final int amount;
  final String subscriberName;
  final String subscriberPhone;
  final String cabinName;
  final int amperes;
  final int invoiceRate;
  final int fixedFee;
  final int charge;
  final int? previousDebtBefore;
  final int debtBefore;
  final int debtAfter;
  final String issuedMonth;
  final DateTime? issuedAt;
  final String? collectorName;
  final int? collectorId;
  final DemoPaymentMethod method;
  int get waivedAmount => debtBefore - debtAfter - amount;
  final List<PaymentAllocation> allocations;
  final bool reversed;

  DemoReceipt markReversed() => DemoReceipt(
    id: id,
    subscriberId: subscriberId,
    amount: amount,
    subscriberName: subscriberName,
    subscriberPhone: subscriberPhone,
    cabinName: cabinName,
    amperes: amperes,
    invoiceRate: invoiceRate,
    fixedFee: fixedFee,
    charge: charge,
    previousDebtBefore: previousDebtBefore,
    debtBefore: debtBefore,
    debtAfter: debtAfter,
    issuedMonth: issuedMonth,
    issuedAt: issuedAt,
    collectorName: collectorName,
    collectorId: collectorId,
    method: method,
    allocations: allocations,
    reversed: true,
  );
}

class DemoCabin {
  const DemoCabin(this.id, this.name, this.capacity);

  final int id;
  final String name;
  final int capacity;
}

class DemoMonthPreview {
  const DemoMonthPreview({
    required this.month,
    required this.invoices,
    required this.exempted,
    required this.charges,
    required this.discounts,
    required this.carried,
  });

  final String month;
  final int invoices;
  final int exempted;
  final int charges;
  final int discounts;
  final int carried;

  int get outstanding => charges + carried;
}

class DemoInvoiceTotals {
  const DemoInvoiceTotals._(
    this.period,
    this.count,
    this.charges,
    this.paid,
    this.outstanding,
  );

  final String period;
  final int count;
  final int charges;
  final int paid;
  final int outstanding;

  factory DemoInvoiceTotals.fromInvoices(
    String period,
    List<PayableInvoice> invoices,
  ) {
    var charges = 0;
    var paid = 0;
    var due = 0;
    for (final i in invoices) {
      charges += i.total;
      paid += i.paid;
      due += i.remaining;
    }
    return DemoInvoiceTotals._(period, invoices.length, charges, paid, due);
  }
}
