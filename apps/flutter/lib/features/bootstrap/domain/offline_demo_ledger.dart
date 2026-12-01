import '../../auth/domain/operator_account.dart';
import '../../payments/domain/payment_plan.dart';
import '../../reports/domain/monthly_report.dart';

/// Disposable synthetic data; no network, credentials or persistence.
class OfflineDemoLedger {
  static const month = '2026-11';
  static const rate = 10000;
  final _rows = <DemoSubscriber>[];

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
  String get status => remaining == 0 ? 'paid' : paid > 0 ? 'partial' : 'unpaid';
}
