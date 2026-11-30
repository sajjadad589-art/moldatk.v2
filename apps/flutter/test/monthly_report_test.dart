import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/reports/data/monthly_report_reader.dart';
import 'package:moldatk_flutter/features/reports/domain/monthly_report.dart';

import 'payment_command_test.dart' as fixture;

Map<String, dynamic> row({
  String id = 'a',
  int charge = 40000,
  int carried = 30000,
  int paid = 15000,
  int remaining = 55000,
  String status = 'partial',
}) => {
  'id': id,
  'generator_id': 'g',
  'subscriber_id': id,
  'month_id': '2026-11',
  'amperes': 5,
  'month_charge': charge,
  'carried_debt': carried,
  'paid_amount': paid,
  'remaining_amount': remaining,
  'status': status,
  'is_exempted': false,
};

void main() {
  test('monthly totals preserve carried debt without adding it twice', () {
    final report = MonthlyReport.aggregate(
      account: fixture.owner,
      month: '2026-11',
      rows: [
        row(),
        row(id: 'b', carried: 0, paid: 40000, remaining: 0, status: 'paid'),
      ],
    );
    expect(report.charges, 80000);
    expect(report.carriedDebt, 30000);
    expect(report.paid, 55000);
    expect(report.outstanding, 55000);
    expect(report.paidCount, 1);
    expect(report.partialCount, 1);
  });

  test('rejects inconsistent, duplicate or foreign accounts', () {
    for (final rows in [
      [row(remaining: 1)],
      [row(), row()],
      [row()..['generator_id'] = 'foreign'],
    ]) {
      expect(
        () => MonthlyReport.aggregate(
          account: fixture.owner,
          month: '2026-11',
          rows: rows,
        ),
        throwsFormatException,
      );
    }
  });

  test('out of order report rows cannot hide missing accounts', () async {
    final reader = MonthlyReportReader(
      (_) async => {'authorized': true, 'epoch': 1},
      (_, _, _, _) async => [row(id: 'b'), row(id: 'a')],
    );
    await expectLater(
      reader.read(fixture.owner, '2026-11'),
      throwsFormatException,
    );
  });

  test('pagination cannot move behind the previous cursor', () async {
    final reader = MonthlyReportReader(
      (_) async => {'authorized': true, 'epoch': 1},
      (_, _, cursor, _) async {
        if (cursor != null) return [row(id: 'a')];
        return List.generate(100, (i) {
          final suffix = i.toString().padLeft(3, '0');
          return row(id: 'b$suffix');
        });
      },
    );
    await expectLater(
      reader.read(fixture.owner, '2026-11'),
      throwsFormatException,
    );
  });

  test('reset epoch change rejects otherwise identical report', () async {
    var reads = 0;
    final reader = MonthlyReportReader(
      (_) async => {'authorized': true, 'epoch': ++reads},
      (_, _, _, _) async => [row()],
    );
    await expectLater(reader.read(fixture.owner, '2026-11'), throwsStateError);
  });

  test('changed projection is not displayed', () async {
    var reads = 0;
    final reader = MonthlyReportReader(
      (_) async => {'authorized': true, 'epoch': 1},
      (_, _, _, _) async => [row(id: '${++reads}')],
    );
    await expectLater(reader.read(fixture.owner, '2026-11'), throwsStateError);
  });
}
