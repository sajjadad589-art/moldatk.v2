import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/payments/domain/payment_reversal_command.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_detail.dart';

import 'payment_command_test.dart' as fixture;

SubscriberDetail current({int epoch = 1, int debt = 25000}) =>
    SubscriberDetail.decode(
      generatorId: 'g',
      subscriberId: 's',
      row: {
        'id': 's',
        'generator_id': 'g',
        'code': '1',
        'full_name': 'Fixture',
        'phone': '',
        'amperes': 5,
        'line_name': 'A',
        'is_exempted': false,
        'tier': 'normal',
        'payment_status': 'partial',
        'amount_due': debt,
        'updated_at': '2026-11-28T01:00:00Z',
      },
      invoiceRows: [
        {
          'id': 'current',
          'generator_id': 'g',
          'subscriber_id': 's',
          'month_id': '2026-11',
          'status': 'partial',
          'total_amount': 40000,
          'paid_amount': 15000,
          'remaining_amount': 25000,
        },
        {
          'id': 'old',
          'generator_id': 'g',
          'subscriber_id': 's',
          'month_id': '2026-10',
          'status': 'paid',
          'total_amount': 30000,
          'paid_amount': 30000,
          'remaining_amount': 0,
        },
      ],
      limit: 2,
      syncEpoch: epoch,
      activeMonth: '2026-11',
    );

void main() {
  final original = fixture.command();

  PaymentReversalCommand prepare({
    String state = 'committed',
    String reason = 'Duplicate collection',
    SubscriberDetail? detail,
  }) => PaymentReversalCommand.prepare(
    account: fixture.owner,
    original: original,
    status: {
      'state': state,
      'requestId': original.payload['requestId'],
      'receipt': fixture.response(original),
    },
    current: detail ?? current(),
    reason: reason,
  );

  test('reversal validates original amount and restored debt', () {
    final command = prepare();
    final response = {
      'ok': true,
      'requestId': command.payload['requestId'],
      'generatorId': 'g',
      'subscriberId': 's',
      'paymentId': command.payload['paymentId'],
      'reversedAmount': 45000,
      'debtAfter': 70000,
      'replayed': false,
    };
    expect(command.verifyReceipt(response), isFalse);
    expect(command.payload.containsKey('amount'), isFalse);
    expect(
      () => command.verifyReceipt({...response, 'reversedAmount': 1}),
      throwsFormatException,
    );
  });

  test('cannot reverse unknown, reversed or stale payment', () {
    expect(() => prepare(state: 'unconfirmed'), throwsFormatException);
    expect(() => prepare(state: 'reversed'), throwsFormatException);
    expect(() => prepare(reason: ' '), throwsFormatException);
    expect(() => prepare(detail: current(epoch: 2)), throwsFormatException);
    expect(() => prepare(detail: current(debt: 1)), throwsFormatException);
  });
}
