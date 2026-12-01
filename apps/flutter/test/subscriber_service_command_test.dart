import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/session_controller.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_service_command.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_service_coordinator.dart';
import 'package:moldatk_flutter/features/subscribers/data/pending_subscriber_service_store.dart';

import 'payment_command_test.dart' as fixture;
import 'subscriber_service_preview_test.dart' as preview;
import 'payment_recovery_coordinator_test.dart' as recovery;
import 'secure_session_store_test.dart' as storage;
import 'session_controller_test.dart' as session;

SubscriberServiceCommand command({String notes = ''}) {
  final detail = preview.detail(notes: notes);
  final options = preview.options();
  return SubscriberServiceCommand.prepare(
    account: fixture.owner,
    detail: detail,
    options: options,
    preview: preview.preview(detail, options),
  );
}

Map<String, Object?> receipt(SubscriberServiceCommand c) => {
  'ok': true,
  'generatorId': 'g',
  'subscriberId': 's',
  'requestId': c.payload['requestId'],
  'tierId': c.payload['tierId'],
  'amperes': 6,
  'discountHalfAmperes': 1,
  'debtAfter': 55000,
  'currentTotal': 55000,
  'replayed': true,
  'updatedAt': '2026-11-29T00:00:00Z',
};

void main() {
  test(
    'frozen service command rejects protected invoice and incorrect debt',
    () {
      final c = command();
      expect(c.plan.totalOutstanding, 55000);
      expect(
        () => command(notes: 'MOLDATK_LUMP_SETTLEMENT'),
        throwsFormatException,
      );
      expect(
        () => c.verifyReceipt(fixture.owner, {...receipt(c), 'debtAfter': 1}),
        throwsFormatException,
      );
      expect(
        () => (c.payload['expectedLedger'] as List).clear(),
        throwsUnsupportedError,
      );
    },
  );

  test('restoration rejects a paid or partially paid current invoice', () {
    final original = command();
    for (final paid in [10000, 50000]) {
      final payload = Map<String, Object?>.of(original.payload);
      final rows = (payload['expectedLedger'] as List)
          .map((row) => Map<String, Object?>.from(row as Map))
          .toList();
      final row = rows.singleWhere(
        (row) => row['id'] == original.plan.currentInvoiceId,
      );
      row['total'] = 50000;
      row['paid'] = paid;
      row['remaining'] = 50000 - paid;
      row['status'] = paid == 50000 ? 'paid' : 'partial';
      payload['expectedLedger'] = rows;
      expect(
        () => SubscriberServiceCommand.restore({
          ...original.toRecoveryJson(),
          'payload': payload,
        }, account: fixture.owner),
        throwsFormatException,
      );
    }
  });

  test('interrupted service archive preserves original command', () async {
    final disk = recovery.PendingDeleteFailureStorage();
    final config = storage.config('abcdefghijklmnopqrst');
    final first = PendingSubscriberServiceStore(config, disk);
    final original = command();
    await first.stage(fixture.owner, original);
    await expectLater(
      first.resolve(fixture.owner, original, receipt(original)),
      throwsStateError,
    );
    final reopened = PendingSubscriberServiceStore(config, disk);
    await expectLater(
      reopened.resolve(fixture.owner, original, {
        ...receipt(original),
        'updatedAt': '2026-11-30T00:00:00Z',
      }),
      throwsStateError,
    );
    expect((await reopened.load(fixture.owner))?.payload, original.payload);
    await reopened.resolve(fixture.owner, original, receipt(original));
    expect(await reopened.load(fixture.owner), isNull);
    await expectLater(
      reopened.stage(fixture.owner, original),
      throwsStateError,
    );
  });

  test(
    'lost response preserves request and exact retry archives once',
    () async {
      final controller = SessionController(recovery.RecoveryGateway());
      addTearDown(controller.dispose);
      await session.login(controller);
      final store = PendingSubscriberServiceStore(
        storage.config('abcdefghijklmnopqrst'),
        storage.MemoryStorage(),
      );
      final original = command();
      var calls = 0;
      final coordinator = SubscriberServiceCoordinator(controller, store, (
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
        coordinator.save(original),
        throwsA(isA<WriteOutcomeUnknown>()),
      );
      await controller.revalidate();
      await expectLater(coordinator.save(command()), throwsStateError);
      expect(calls, 1);
      await controller.revalidate();
      expect(await coordinator.retry(original), DateTime.utc(2026, 11, 29));
      expect(await store.load(fixture.owner), isNull);
      expect(calls, 2);
    },
  );
}
