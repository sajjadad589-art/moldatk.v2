import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/session_controller.dart';
import 'package:moldatk_flutter/features/payments/data/pending_payment_store.dart';
import 'package:moldatk_flutter/features/payments/domain/payment_collection_coordinator.dart';
import 'package:moldatk_flutter/features/payments/domain/payment_recovery_coordinator.dart';

import 'payment_command_test.dart' as payment;
import 'payment_recovery_coordinator_test.dart' as recovery;
import 'secure_session_store_test.dart' as storage;
import 'session_controller_test.dart' as session;

void main() {
  test(
    'committed payment survives response loss and app process restart',
    () async {
      final config = storage.config('abcdefghijklmnopqrst');
      final persisted = storage.MemoryStorage();
      final original = payment.command();
      final requestId = original.payload['requestId'];
      final committed = <Object?, Object?>{};
      int dispatches = 0;
      final before = SessionController(recovery.RecoveryGateway());
      addTearDown(before.dispose);
      await session.login(before);
      final firstStore = PendingPaymentStore(config, persisted);
      final first = PaymentCollectionCoordinator(before, firstStore, (
        _,
        request,
      ) async {
        dispatches++;
        committed[request.payload['requestId']] = payment.response(request);
        throw TimeoutException('Fixture loses response after commit');
      });

      await expectLater(
        first.collect(original),
        throwsA(isA<WriteOutcomeUnknown>()),
      );
      expect(
        (await firstStore.load(payment.owner))?.payload['requestId'],
        requestId,
      );

      // Recreate the session and store; the simulated durable storage alone survives.
      final second = SessionController(recovery.RecoveryGateway());
      addTearDown(second.dispose);
      await session.login(second);
      final restored = PendingPaymentStore(config, persisted);
      final rescanned = await restored.load(payment.owner);
      expect(rescanned?.payload, original.payload);
      final lookup = PaymentRecoveryCoordinator(second, restored, (
        _,
        request,
      ) async {
        final id = request.payload['requestId'];
        return {
          'state': 'committed',
          'requestId': id,
          'receipt': committed[id],
        };
      });
      final outcome = await lookup.recover();
      expect(outcome.state, PaymentRecoveryState.committed);
      expect(
        outcome.receipt?.paymentId,
        payment.response(original)['paymentId'],
      );
      expect(await restored.load(payment.owner), isNull);
      expect(persisted.values.keys.single, contains('.receipt.'));

      final after = PaymentCollectionCoordinator(second, restored, (
        _,
        request,
      ) async {
        dispatches++;
        return payment.response(request);
      });
      await expectLater(after.collect(original), throwsStateError);
      expect(dispatches, 1);
      expect(committed.length, 1);
    },
  );
}
