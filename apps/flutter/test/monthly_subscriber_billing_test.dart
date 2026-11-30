import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/operator_account.dart';
import 'package:moldatk_flutter/features/reports/domain/monthly_report.dart';

void main() {
  test(
    'monthly billing card amounts use validated ledger and remaining debt',
    () {
      final account = OperatorAccount.fromJson({
        'userId': 'owner',
        'generatorId': 'gen',
        'generatorName': 'fixture',
        'role': 'generator_admin',
      });
      final report = MonthlyReport.aggregate(
        account: account,
        month: '2026-11',
        rows: [
          for (final entry in [
            ('paid', 50000, 0),
            ('partial', 20000, 30000),
            ('unpaid', 0, 50000),
          ])
            {
              'id': 'invoice-${entry.$1}',
              'subscriber_id': entry.$1,
              'generator_id': 'gen',
              'month_id': '2026-11',
              'amperes': 5,
              'month_charge': 50000,
              'carried_debt': 0,
              'paid_amount': entry.$2,
              'remaining_amount': entry.$3,
              'status': entry.$1,
              'is_exempted': false,
            },
        ],
      );
      expect(report.bySubscriber['paid']!.displayAmount, 50000);
      expect(report.bySubscriber['partial']!.displayAmount, 30000);
      expect(report.bySubscriber['unpaid']!.displayAmount, 50000);
      expect(report.bySubscriber['unknown'], isNull);
      expect(report.outstanding, 80000);
    },
  );
}
