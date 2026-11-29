import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/session_controller.dart';
import 'package:moldatk_flutter/features/settings/domain/initial_tariff_command.dart';
import 'package:moldatk_flutter/features/settings/domain/initial_tariff_coordinator.dart';
import 'package:moldatk_flutter/features/settings/data/pending_initial_tariff_store.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_draft.dart';

import 'payment_command_test.dart' as fixture;
import 'payment_recovery_coordinator_test.dart' as recovery;
import 'secure_session_store_test.dart' as storage;
import 'session_controller_test.dart' as session;

InitialTariffCommand command({int normal = 10000}) =>
    InitialTariffCommand.prepare(
      account: fixture.owner,
      options: SubscriberDraftContext(
        currentMonth: '',
        syncEpoch: 1,
        actorId: fixture.owner.userId,
        generatorId: fixture.owner.generatorId,
        hasPricing: false,
        canAdd: true,
        canApplyFree: true,
        tiers: const [],
        lines: const [],
        history: const [],
      ),
      prices: {'normal': normal, 'commercial': 15000, 'golden': 20000},
      now: DateTime.utc(2026, 11, 30, 22),
    );

Map<String, Object?> receipt(InitialTariffCommand c) => {
  'ok': true,
  'generatorId': c.generatorId,
  'epoch': c.epoch,
  'requestId': c.payload['requestId'],
  'month': c.payload['month'],
  'prices': c.payload['prices'],
  'invoicesCreated': 0,
  'tiers': [
    for (final type in InitialTariffCommand.labels.keys)
      {
        'id': 'tier-$type',
        'type': type,
        'nameAr': InitialTariffCommand.labels[type],
        'fixedFee': 0,
        'pricePerAmpere': type == 'free'
            ? 0
            : (c.payload['prices'] as Map)[type],
      },
  ],
  'createdAt': '2026-12-01T00:00:00Z',
  'replayed': true,
};

void main() {
  test('initial tariff requires positive rates and zero invoices', () {
    final c = command();
    expect(c.payload['month'], '2026-12');
    expect(() => command(normal: 0), throwsFormatException);
    expect(
      c.verifyReceipt(fixture.owner, receipt(c)),
      DateTime.utc(2026, 12, 1),
    );
    expect(
      () =>
          c.verifyReceipt(fixture.owner, {...receipt(c), 'invoicesCreated': 1}),
      throwsFormatException,
    );
  });

  test('lost reply retains original initial tariff request', () async {
    final controller = SessionController(recovery.RecoveryGateway());
    addTearDown(controller.dispose);
    await session.login(controller);
    final store = PendingInitialTariffStore(
      storage.config('abcdefghijklmnopqrst'),
      storage.MemoryStorage(),
    );
    final original = command();
    var calls = 0;
    final coordinator = InitialTariffCoordinator(controller, store, (
      _,
      c,
    ) async {
      expect(c.payload, original.payload);
      if (++calls == 1) throw StateError('Lost response');
      return receipt(c);
    });
    await expectLater(
      coordinator.save(original),
      throwsA(isA<WriteOutcomeUnknown>()),
    );
    await controller.revalidate();
    expect((await store.load(fixture.owner))?.payload, original.payload);
    expect(await coordinator.retry(original), DateTime.utc(2026, 12, 1));
    expect(await store.load(fixture.owner), isNull);
  });
}
