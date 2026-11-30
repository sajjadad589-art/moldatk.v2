import '../../auth/domain/operator_account.dart';

/// Validated individual monthly ledger projection.
class MonthlySubscriberBilling {
  const MonthlySubscriberBilling._(this.status, this.paid, this.remaining);

  final String status;
  final int paid;
  final int remaining;

  int get displayAmount => status == 'paid' ? paid : remaining;
}

/// Monthly account projection, not a cashbox receipt total.
class MonthlyReport {
  const MonthlyReport._({
    required this.month,
    required this.subscribers,
    required this.amperes,
    required this.charges,
    required this.carriedDebt,
    required this.paid,
    required this.outstanding,
    required this.paidCount,
    required this.partialCount,
    required this.unpaidCount,
    required this.freeCount,
    required this.bySubscriber,
  });

  final String month;
  final int subscribers;
  final int amperes;
  final int charges;
  final int carriedDebt;
  final int paid;
  final int outstanding;
  final int paidCount;
  final int partialCount;
  final int unpaidCount;
  final int freeCount;
  final Map<String, MonthlySubscriberBilling> bySubscriber;

  static bool validMonth(String month) =>
      RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(month);

  factory MonthlyReport.aggregate({
    required OperatorAccount account,
    required String month,
    required List<Map<String, dynamic>> rows,
  }) {
    if (account.role != OperatorRole.owner || !validMonth(month)) {
      throw const FormatException('Invalid report scope');
    }
    final ids = <String>{};
    final subscribers = <String>{};
    final billing = <String, MonthlySubscriberBilling>{};
    var amps = 0;
    var charges = 0;
    var carried = 0;
    var paid = 0;
    var outstanding = 0;
    var paidCount = 0;
    var partialCount = 0;
    var unpaidCount = 0;
    var freeCount = 0;

    int money(Object? v) {
      if (v is! int || v < 0 || v > 100000000000000) {
        throw const FormatException('Invalid report amount');
      }
      return v;
    }

    for (final row in rows) {
      final id = row['id'];
      final subscriber = row['subscriber_id'];
      if (row['generator_id'] != account.generatorId ||
          row['month_id'] != month ||
          id is! String ||
          id.isEmpty ||
          !ids.add(id) ||
          subscriber is! String ||
          subscriber.isEmpty ||
          !subscribers.add(subscriber) ||
          row['is_exempted'] is! bool) {
        throw const FormatException('Invalid or duplicate report row');
      }
      final charge = money(row['month_charge']);
      final debt = money(row['carried_debt']);
      final payment = money(row['paid_amount']);
      final due = money(row['remaining_amount']);
      final exempted = row['is_exempted'] == true;
      if (payment > charge ||
          due != debt + charge - payment ||
          (exempted && (charge != 0 || payment != 0 || due != 0))) {
        throw const FormatException('Report ledger needs reconciliation');
      }
      final status = exempted
          ? 'free'
          : due == 0
          ? 'paid'
          : payment > 0
          ? 'partial'
          : 'unpaid';
      if (row['status'] != status) {
        throw const FormatException('Report status mismatch');
      }
      billing[subscriber] = MonthlySubscriberBilling._(status, payment, due);
      switch (status) {
        case 'free':
          freeCount++;
        case 'paid':
          paidCount++;
        case 'partial':
          partialCount++;
        case 'unpaid':
          unpaidCount++;
      }
      amps += money(row['amperes']);
      charges += charge;
      carried += debt;
      paid += payment;
      outstanding += due;
    }
    return MonthlyReport._(
      month: month,
      subscribers: subscribers.length,
      amperes: amps,
      charges: charges,
      carriedDebt: carried,
      paid: paid,
      outstanding: outstanding,
      paidCount: paidCount,
      partialCount: partialCount,
      unpaidCount: unpaidCount,
      freeCount: freeCount,
      bySubscriber: Map.unmodifiable(billing),
    );
  }
}
