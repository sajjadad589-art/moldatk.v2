import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/payments/domain/lump_settlement_plan.dart';
import 'package:moldatk_flutter/features/payments/domain/lump_settlement_receipt.dart';
import 'package:moldatk_flutter/features/payments/domain/payment_plan.dart';

const request = '99999999-0000-4000-8000-999999999999';
final plan = LumpSettlementPlan.calculate(
  activeMonth: '2026-11',
  amount: 45000,
  recordedOutstanding: 85000,
  completeHistory: true,
  hasActiveTariff: true,
  invoices: const [
    PayableInvoice(
      id: 'invoice',
      month: '2026-11',
      status: 'unpaid',
      total: 85000,
      paid: 0,
      remaining: 85000,
    ),
  ],
);

Map<String, Object?> receipt() => {
  'ok': true,
  'requestId': request,
  'generatorId': 'generator',
  'subscriberId': 'subscriber',
  'paymentId': 'flutter-lump-$request',
  'receiptNumber': 'REC-$request',
  'receivedAt': '2026-11-30T10:00:00Z',
  'replayed': true,
  'amountIqd': 45000,
  'waivedAmount': 40000,
  'debtBefore': 85000,
  'debtAfter': 0,
  'allocations': [
    {
      'invoiceId': 'invoice',
      'month': '2026-11',
      'amount': 45000,
      'waived': 40000,
      'originalTotal': 85000,
      'paidBefore': 0,
    },
  ],
};

LumpSettlementReceipt decode(Map<String, Object?> status) =>
    LumpSettlementReceipt.fromStatus(
      status: status,
      requestId: request,
      generatorId: 'generator',
      subscriberId: 'subscriber',
      plan: plan,
    );

Map<String, Object?> committed(Map<String, Object?> value) => {
  'state': 'committed',
  'requestId': request,
  'receipt': value,
};

void main() {
  test('valid receipt distinguishes collected money and debt waiver', () {
    final result = decode(committed(receipt()));
    expect(result.received, 45000);
    expect(result.waived, 40000);
    expect(result.debtBefore, 85000);
    expect(result.debtAfter, 0);
  });

  test('reversed or unconfirmed status cannot produce an active receipt', () {
    for (final state in ['reversed', 'unconfirmed']) {
      expect(
        () => decode({...committed(receipt()), 'state': state}),
        throwsFormatException,
      );
    }
  });

  test('rejects altered amounts, identity and allocations', () {
    for (final change in [
      {'waivedAmount': 0},
      {'amountIqd': 85000},
      {'subscriberId': 'other'},
      {'allocations': []},
      {'receiptNumber': 'different'},
      {'receivedAt': 'invalid'},
    ]) {
      expect(
        () => decode(committed({...receipt(), ...change})),
        throwsFormatException,
      );
    }
  });
}
