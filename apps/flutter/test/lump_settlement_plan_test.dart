import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/payments/domain/lump_settlement_plan.dart';
import 'package:moldatk_flutter/features/payments/domain/payment_plan.dart';

const invoices = [
  PayableInvoice(
    id: 'old',
    month: '2026-10',
    status: 'unpaid',
    total: 30000,
    paid: 0,
    remaining: 30000,
  ),
  PayableInvoice(
    id: 'current',
    month: '2026-11',
    status: 'partial',
    total: 50000,
    paid: 10000,
    remaining: 40000,
  ),
];

LumpSettlementPlan plan({
  int amount = 45000,
  int due = 70000,
  bool complete = true,
}) => LumpSettlementPlan.calculate(
  activeMonth: '2026-11',
  amount: amount,
  recordedOutstanding: due,
  completeHistory: complete,
  hasActiveTariff: true,
  invoices: invoices,
);

void main() {
  test('settlement separates cash and waiver, preserving prior receipts', () {
    final result = plan();
    expect(result.received, 45000);
    expect(result.waived, 25000);
    expect(result.debtAfter, 0);
    expect(result.allocations.first.received, 30000);
    expect(result.allocations.last.received, 15000);
    expect(result.allocations.last.paidAfter, 25000);
    expect(result.allocations.last.adjustedTotal, 25000);
  });

  test('full amount does not waive any debt', () {
    final result = plan(amount: 70000);
    expect(result.waived, 0);
    expect(result.debtAfter, 0);
  });

  test('invalid amount or unreconciled ledger is refused', () {
    expect(() => plan(amount: 0), throwsFormatException);
    expect(() => plan(amount: 70001), throwsFormatException);
    expect(() => plan(due: 80000), throwsFormatException);
    expect(() => plan(complete: false), throwsFormatException);
  });
}
