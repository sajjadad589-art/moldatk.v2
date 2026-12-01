import '../../auth/domain/operator_account.dart';
import '../../payments/domain/payment_plan.dart';
import '../../reports/domain/monthly_report.dart';

/// Disposable synthetic data; no network, credentials or persistence.
class OfflineDemoLedger {
  static const month = '2026-11';
  static const rate = 10000;
  final _rows = <DemoSubscriber>[];
  final _receipts = <DemoReceipt>[];
  final _cabins = <DemoCabin>[
    const DemoCabin(1, 'كابينة 1', 500),
    const DemoCabin(2, 'كابينة 2', 500),
    const DemoCabin(3, 'كابينة 3', 500),
  ];
  final _withdrawals = <int>[];
  int _newInvoiceRate = rate;
  int _lastResetReceiptId = 0;

  int get newInvoiceRate => _newInvoiceRate;
  List<DemoCabin> get cabins => List.unmodifiable(_cabins);
  List<int> get withdrawals => List.unmodifiable(_withdrawals);
  int get withdrawn => _withdrawals.fold(0, (sum, amount) => sum + amount);
  int get cashBalance => report.paid - withdrawn;

  int cabinLoad(int id) => _rows
      .where((s) => s.cabinId == id)
      .fold(0, (sum, s) => sum + s.amperes);

  DemoCabin cabin(int id) => _cabins.singleWhere((c) => c.id == id);

  void setNewInvoiceRate(int value) {
    if (value < 1 || value > 1000000) {
      throw const FormatException('Invalid demo tariff');
    }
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
      _cabins.add(DemoCabin(_cabins.length + 1, trimmed, capacity));
      return;
    }
    final index = _cabins.indexWhere((c) => c.id == id);
    if (index < 0 || capacity < cabinLoad(id)) {
      throw const FormatException('Invalid demo capacity');
    }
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
    _rows[index] = s.copyWith(cabinId: cabinId);
  }

  void resetCashbox() {
    final balance = cashBalance;
    if (balance <= 0) throw const FormatException('Empty demo cashbox');
    _withdrawals.add(balance);
    _lastResetReceiptId = _receipts.length;
  }

  bool canReverse(DemoReceipt receipt) =>
      !receipt.reversed &&
      receipt.id > _lastResetReceiptId &&
      receipt.amount <= cashBalance;

  List<DemoReceipt> get receipts => List.unmodifiable(_receipts);

  DemoSubscriber subscriber(int id) => _rows.singleWhere((s) => s.id == id);

  OfflineDemoLedger() {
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

  MonthlyReport get report => MonthlyReport.aggregate(
    account: OperatorAccount.fromJson({
      'userId': 'fixture-owner',
      'generatorId': 'fixture-generator',
      'generatorName': 'مولدة تجريبية',
      'role': 'generator_admin',
    }),
    month: month,
    rows: [
      for (final s in _rows)
        {
          'id': 'invoice-${s.id}',
          'subscriber_id': 'subscriber-${s.id}',
          'generator_id': 'fixture-generator',
          'month_id': month,
          'is_exempted': false,
          'amperes': s.amperes,
          'month_charge': s.charge,
          'carried_debt': 0,
          'paid_amount': s.paid,
          'remaining_amount': s.remaining,
          'status': s.status,
        },
    ],
  );

  void add(String name, int amperes, {int cabinId = 1}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty ||
        trimmed.length > 100 ||
        amperes < 1 ||
        amperes > 100 ||
        _rows.length >= 1000 ||
        !_cabins.any((c) => c.id == cabinId) ||
        cabinLoad(cabinId) + amperes > cabin(cabinId).capacity) {
      throw const FormatException('Invalid demo subscriber');
    }
    _rows.add(
      DemoSubscriber(
        id: _rows.length + 1,
        name: trimmed,
        amperes: amperes,
        paid: 0,
        cabinId: cabinId,
        invoiceRate: _newInvoiceRate,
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
    _rows[index] = s.copyWith(name: trimmed);
  }

  void reverse(int receiptId) {
    final index = _receipts.indexWhere((r) => r.id == receiptId);
    if (index < 0 || !canReverse(_receipts[index])) {
      throw const FormatException('Invalid demo receipt');
    }
    final receipt = _receipts[index];
    final row = _rows.indexWhere((s) => s.id == receipt.subscriberId);
    if (row < 0 || _rows[row].paid < receipt.amount) {
      throw const FormatException('Invalid demo balance');
    }
    final s = _rows[row];
    _rows[row] = s.copyWith(paid: s.paid - receipt.amount);
    _receipts[index] = DemoReceipt(
      id: receipt.id,
      subscriberId: receipt.subscriberId,
      amount: receipt.amount,
      reversed: true,
    );
  }

  void collect(int id, int amount) {
    final index = _rows.indexWhere((s) => s.id == id);
    if (index < 0) throw const FormatException('Unknown demo subscriber');
    final s = _rows[index];
    final plan = PaymentPlan.calculate(
      activeMonth: month,
      amount: amount,
      recordedOutstanding: s.remaining,
      completeHistory: true,
      hasActiveTariff: true,
      invoices: [
        PayableInvoice(
          id: 'invoice-$id',
          month: month,
          status: s.status,
          total: s.charge,
          paid: s.paid,
          remaining: s.remaining,
        ),
      ],
    );
    _rows[index] = s.copyWith(paid: plan.currentPaidAfter);
    _receipts.add(
      DemoReceipt(
        id: _receipts.length + 1,
        subscriberId: id,
        amount: plan.received,
      ),
    );
  }
}

class DemoSubscriber {
  const DemoSubscriber({
    required this.id,
    required this.name,
    required this.amperes,
    required this.paid,
    this.cabinId = 1,
    this.invoiceRate = OfflineDemoLedger.rate,
  });

  final int id;
  final String name;
  final int amperes;
  final int paid;

  final int cabinId;
  final int invoiceRate;

  DemoSubscriber copyWith({String? name, int? paid, int? cabinId}) =>
      DemoSubscriber(
        id: id,
        name: name ?? this.name,
        amperes: amperes,
        paid: paid ?? this.paid,
        cabinId: cabinId ?? this.cabinId,
        invoiceRate: invoiceRate,
      );

  int get charge => amperes * invoiceRate;
  int get remaining => charge - paid;
  String get status => remaining == 0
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
    this.reversed = false,
  });

  final int id;
  final int subscriberId;
  final int amount;
  final bool reversed;
}

class DemoCabin {
  const DemoCabin(this.id, this.name, this.capacity);

  final int id;
  final String name;
  final int capacity;
}
