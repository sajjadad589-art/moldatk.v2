import '../../auth/domain/operator_account.dart';
import '../../payments/domain/payment_plan.dart';
import '../../reports/domain/monthly_report.dart';

/// Disposable synthetic data; no network, credentials or persistence.
class OfflineDemoLedger {
  static const month = '2026-11';
  static const rate = 10000;
  final _rows = <DemoSubscriber>[];
  final _receipts = <DemoReceipt>[];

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

  void add(String name, int amperes) {
    final trimmed = name.trim();
    if (trimmed.isEmpty ||
        trimmed.length > 100 ||
        amperes < 1 ||
        amperes > 100 ||
        _rows.length >= 1000) {
      throw const FormatException('Invalid demo subscriber');
    }
    _rows.add(
      DemoSubscriber(
        id: _rows.length + 1,
        name: trimmed,
        amperes: amperes,
        paid: 0,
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
    _rows[index] = DemoSubscriber(
      id: s.id,
      name: trimmed,
      amperes: s.amperes,
      paid: s.paid,
    );
  }

  void reverse(int receiptId) {
    final index = _receipts.indexWhere((r) => r.id == receiptId);
    if (index < 0 || _receipts[index].reversed) {
      throw const FormatException('Invalid demo receipt');
    }
    final receipt = _receipts[index];
    final row = _rows.indexWhere((s) => s.id == receipt.subscriberId);
    if (row < 0 || _rows[row].paid < receipt.amount) {
      throw const FormatException('Invalid demo balance');
    }
    final s = _rows[row];
    _rows[row] = DemoSubscriber(
      id: s.id,
      name: s.name,
      amperes: s.amperes,
      paid: s.paid - receipt.amount,
    );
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
    _rows[index] = DemoSubscriber(
      id: id,
      name: s.name,
      amperes: s.amperes,
      paid: plan.currentPaidAfter,
    );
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
  });

  final int id;
  final String name;
  final int amperes;
  final int paid;

  int get charge => amperes * OfflineDemoLedger.rate;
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
