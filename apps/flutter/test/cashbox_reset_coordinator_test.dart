import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/session_controller.dart';
import 'package:moldatk_flutter/features/cashbox/data/pending_cashbox_reset_store.dart';
import 'package:moldatk_flutter/features/cashbox/domain/cashbox_reset_command.dart';
import 'package:moldatk_flutter/features/cashbox/domain/cashbox_reset_coordinator.dart';

import 'payment_command_test.dart' as fixture;
import 'payment_recovery_coordinator_test.dart' as recovery;
import 'secure_session_store_test.dart' as storage;
import 'session_controller_test.dart' as session;

Map<String, Object?> observation() => {
  'ok': true,
  'generatorId': 'g',
  'epoch': 1,
  'balance': 45000,
  'reset_id': null,
  'reset_at': null,
  'lastSequence': 9,
};

CashboxResetCommand command() => CashboxResetCommand.prepare(
  account: fixture.owner,
  epoch: 1,
  observation: observation(),
);

Map<String, Object?> receipt(CashboxResetCommand command) => {
  'ok': true,
  'generatorId': 'g',
  'epoch': 1,
  'requestId': command.payload['requestId'],
  'reset_id': command.payload['requestId'],
  'reset_at': '2026-11-29T00:00:00Z',
  'previousBalance': 45000,
  'baselineSequence': 9,
  'balance': 0,
  'replayed': true,
};

void main() {
  test('observation and receipt bind balance and sequence', () {
    final value = command();
    expect(value.payload['expectedLastSequence'], 9);
    expect(value.verifyReceipt(fixture.owner, receipt(value)).balance, 0);
    expect(
      () => value.verifyReceipt(fixture.owner, {
        ...receipt(value),
        'baselineSequence': 8,
      }),
      throwsFormatException,
    );
    expect(
      () => CashboxResetCommand.prepare(
        account: fixture.owner,
        epoch: 1,
        observation: {...observation(), 'generatorId': 'foreign'},
      ),
      throwsFormatException,
    );
  });

  test('lost reset reply retains the exact request until confirmed', () async {
    final controller = SessionController(recovery.RecoveryGateway());
    addTearDown(controller.dispose);
    await session.login(controller);
    final store = PendingCashboxResetStore(
      storage.config('abcdefghijklmnopqrst'),
      storage.MemoryStorage(),
    );
    final original = command();
    var calls = 0;
    final coordinator = CashboxResetCoordinator(controller, store, (
      account,
      request,
    ) async {
      calls++;
      expect(request.payload, original.payload);
      expect((await store.load(account))?.payload, original.payload);
      if (calls == 1) throw StateError('Lost response');
      return receipt(request);
    });
    await expectLater(
      coordinator.reset(original),
      throwsA(isA<WriteOutcomeUnknown>()),
    );
    await controller.revalidate();
    await expectLater(coordinator.reset(command()), throwsStateError);
    expect(calls, 1);
    await controller.revalidate();
    expect((await coordinator.retry(original)).balance, 0);
    expect(await store.load(fixture.owner), isNull);
    expect(calls, 2);
  });
}
