import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_draft.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_line_command.dart';

import 'payment_command_test.dart' as fixture;

SubscriberDraftContext options({int epoch = 1, String actor = 'owner'}) =>
    SubscriberDraftContext(
      currentMonth: '2026-11',
      syncEpoch: epoch,
      actorId: actor,
      generatorId: 'g',
      hasPricing: true,
      canAdd: true,
      canApplyFree: false,
      tiers: const [],
      lines: const [SubscriberLineOption('new', 'New line')],
      history: const [],
    );

void main() {
  test('move includes no financial fields and verifies scoped receipt', () {
    final command = SubscriberLineCommand.prepare(
      account: fixture.owner,
      detail: fixture.detail(),
      options: options(),
      lineId: 'new',
    );
    expect(command.payload.keys.toSet(), {
      'requestId',
      'subscriberId',
      'lineId',
      'expectedUpdatedAt',
    });
    expect(command.headers['x-moldatk-sync-epoch'], '1');
    final response = {
      'ok': true,
      'requestId': command.payload['requestId'],
      'generatorId': 'g',
      'subscriberId': 's',
      'replayed': false,
    };
    expect(command.verifyReceipt(response), isFalse);
    expect(
      () => command.verifyReceipt({...response, 'generatorId': 'foreign'}),
      throwsFormatException,
    );
  });

  test('stale options, foreign actor and unknown line rejected', () {
    for (final context in [options(epoch: 2), options(actor: 'other')]) {
      expect(
        () => SubscriberLineCommand.prepare(
          account: fixture.owner,
          detail: fixture.detail(),
          options: context,
          lineId: 'new',
        ),
        throwsFormatException,
      );
    }
    expect(
      () => SubscriberLineCommand.prepare(
        account: fixture.owner,
        detail: fixture.detail(),
        options: options(),
        lineId: 'foreign',
      ),
      throwsFormatException,
    );
  });
}
