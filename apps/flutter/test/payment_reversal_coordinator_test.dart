import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/session_controller.dart';
import 'package:moldatk_flutter/features/payments/data/pending_reversal_store.dart';
import 'package:moldatk_flutter/features/payments/domain/payment_reversal_command.dart';
import 'package:moldatk_flutter/features/payments/domain/payment_reversal_coordinator.dart';

import 'payment_command_test.dart' as fixture;
import 'payment_reversal_command_test.dart' as reversal;
import 'payment_recovery_coordinator_test.dart' as recovery;
import 'secure_session_store_test.dart' as storage;
import 'session_controller_test.dart' as session;

PaymentReversalCommand command() {
  final original = fixture.command();
  return PaymentReversalCommand.prepare(
    account: fixture.owner,
    original: original,
    status: {
      'state': 'committed',
      'requestId': original.payload['requestId'],
      'receipt': fixture.response(original),
    },
    current: reversal.current(),
    reason: 'Duplicate collection',
  );
}

Map<String, Object?> response(PaymentReversalCommand command) => {
  'ok': true,
  'requestId': command.payload['requestId'],
  'generatorId': 'g',
  'subscriberId': 's',
  'paymentId': command.payload['paymentId'],
  'reversedAmount': 45000,
  'debtAfter': 70000,
  'replayed': true,
};

void main() {
  late SessionController controller;
  late PendingReversalStore store;

  setUp(() async {
    controller = SessionController(recovery.RecoveryGateway());
    await session.login(controller);
    store = PendingReversalStore(
      storage.config('abcdefghijklmnopqrst'),
      storage.MemoryStorage(),
    );
  });

  tearDown(() => controller.dispose());

  test(
    'lost reply retains original reversal; retry uses same request',
    () async {
      final original = command();
      var calls = 0;
      final coordinator = PaymentReversalCoordinator(controller, store, (
        account,
        request,
      ) async {
        calls++;
        expect((await store.load(account))?.payload, original.payload);
        expect(request.payload, original.payload);
        if (calls == 1) throw StateError('Lost reply');
        return response(request);
      });
      await expectLater(
        coordinator.reverse(original),
        throwsA(isA<WriteOutcomeUnknown>()),
      );
      await controller.revalidate();
      await expectLater(coordinator.reverse(command()), throwsStateError);
      expect(calls, 1);
      await controller.revalidate();
      expect(await coordinator.retryPending(), isTrue);
      expect(calls, 2);
      expect(await store.load(fixture.owner), isNull);
    },
  );

  test('archived reversal cannot be dispatched again', () async {
    final original = command();
    var calls = 0;
    final coordinator = PaymentReversalCoordinator(controller, store, (
      _,
      request,
    ) async {
      calls++;
      return response(request);
    });
    expect(await coordinator.reverse(original), isTrue);
    expect(await store.load(fixture.owner), isNull);
    await expectLater(coordinator.reverse(original), throwsStateError);
    expect(calls, 1);
    await controller.revalidate();
    await expectLater(coordinator.retryPending(), throwsStateError);
    expect(calls, 1);
  });

  test('invalid reversal receipt retains encrypted command', () async {
    final value = command();
    final coordinator = PaymentReversalCoordinator(
      controller,
      store,
      (_, request) async => {...response(request), 'reversedAmount': 1},
    );
    await expectLater(
      coordinator.reverse(value),
      throwsA(isA<WriteOutcomeUnknown>()),
    );
    expect((await store.load(fixture.owner))?.payload, value.payload);
  });
}
