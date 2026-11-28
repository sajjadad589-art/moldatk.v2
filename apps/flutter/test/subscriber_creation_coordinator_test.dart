import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/session_controller.dart';
import 'package:moldatk_flutter/features/subscribers/data/pending_subscriber_creation_store.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_creation_coordinator.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_create_command.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_draft.dart';
import 'package:moldatk_flutter/features/subscribers/domain/onboarding_plan.dart';

import 'payment_recovery_coordinator_test.dart' as recovery;
import 'payment_command_test.dart' as payment;
import 'secure_session_store_test.dart' as storage;
import 'session_controller_test.dart' as session;

SubscriberCreateCommand command({String actor = 'owner'}) =>
    SubscriberCreateCommand.prepare(
      context: SubscriberDraftContext(
        currentMonth: '2026-11',
        syncEpoch: 1,
        actorId: actor,
        generatorId: 'g',
        hasPricing: true,
        canAdd: true,
        canApplyFree: false,
        tiers: const [
          SubscriberTierOption(id: 'normal', type: 'normal', name: 'Normal'),
        ],
        lines: const [SubscriberLineOption('line', 'Line')],
        history: const [],
      ),
      name: 'Fixture',
      code: '',
      phone: '',
      tierId: 'normal',
      lineId: 'line',
      amperes: 5,
      discountAmperes: 0,
      mode: OnboardingDebtMode.none,
    );

void main() {
  late SessionController controller;
  late PendingSubscriberCreationStore store;

  setUp(() async {
    controller = SessionController(recovery.RecoveryGateway());
    await session.login(controller);
    store = PendingSubscriberCreationStore(
      storage.config('abcdefghijklmnopqrst'),
      storage.MemoryStorage(),
    );
  });

  tearDown(() => controller.dispose());

  test('lost reply retains exact command for explicit retry', () async {
    final original = command();
    var calls = 0;
    final coordinator = SubscriberCreationCoordinator(
      controller,
      store,
      (_) async => {'authorized': true, 'epoch': 1},
      (account, intent) async {
        calls++;
        expect(
          (await store.load(account))?.command.requestId,
          original.requestId,
        );
        expect(intent.command.payload, original.payload);
        if (calls == 1) throw StateError('Lost response');
        return {
          'ok': true,
          'requestId': original.requestId,
          'generatorId': 'g',
          'subscriberId': 'sub-${original.requestId}',
          'amountDueIqd': 0,
          'replayed': true,
        };
      },
    );
    await expectLater(
      coordinator.create(original),
      throwsA(isA<WriteOutcomeUnknown>()),
    );
    await controller.revalidate();
    await expectLater(coordinator.create(command()), throwsStateError);
    expect(calls, 1);
    await controller.revalidate();
    final receipt = await coordinator.retryPending();
    expect(receipt.replayed, isTrue);
    expect(await store.load(payment.owner), isNull);
    expect(calls, 2);
  });

  test('wrong draft actor cannot reach dispatch or storage', () async {
    final coordinator = SubscriberCreationCoordinator(
      controller,
      store,
      (_) async => {'authorized': true, 'epoch': 1},
      (_, _) async => throw StateError('Must not dispatch'),
    );
    await expectLater(
      coordinator.create(command(actor: 'other')),
      throwsStateError,
    );
    expect(await store.load(payment.owner), isNull);
  });
}
