import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/session_controller.dart';
import 'package:moldatk_flutter/features/settings/domain/month_activation_command.dart';
import 'package:moldatk_flutter/features/settings/data/pending_month_activation_store.dart';
import 'package:moldatk_flutter/features/settings/domain/month_activation_coordinator.dart';
import 'payment_command_test.dart' as fixture;
import 'payment_recovery_coordinator_test.dart' as recovery;
import 'secure_session_store_test.dart' as storage;
import 'session_controller_test.dart' as session;

MonthPreviewRequest request() => MonthPreviewRequest.restore(fixture.owner, 1, {
  'expectedActiveMonth': '2026-11',
  'targetMonth': '2026-12',
  'prices': {
    'n': {'pricePerAmpere': 10000, 'fixedFee': 0},
  },
});

Map<String, Object?> response(MonthPreviewRequest r) => {
  'ok': true,
  'generatorId': 'g',
  'epoch': 1,
  'activeMonth': '2026-11',
  'targetMonth': '2026-12',
  'subscribers': 2,
  'exempted': 1,
  'zeroCharge': 0,
  'newCharges': 45000,
  'discounts': 5000,
  'carriedDebt': 30000,
  'expectedOutstanding': 75000,
  'prices': r.payload['prices'],
  'snapshotFingerprint': List.filled(64, 'a').join(),
  'previewOnly': true,
};

MonthActivationCommand command() {
  final r = request();
  return MonthActivationCommand.prepare(
    fixture.owner,
    MonthBillingPreview.decode(r, response(r)),
  );
}

Map<String, Object?> receipt(MonthActivationCommand c) => {
  'ok': true,
  'generatorId': 'g',
  'epoch': 1,
  'requestId': c.payload['requestId'],
  'targetMonth': '2026-12',
  'invoicesCreated': 2,
  'newCharges': 45000,
  'discounts': 5000,
  'carriedDebt': 30000,
  'expectedOutstanding': 75000,
  'activatedAt': '2026-12-01T00:00:00Z',
  'replayed': true,
};

void main() {
  test('next month rollover and confirmed totals', () {
    expect(MonthPreviewRequest.nextMonth('2026-12'), '2027-01');
    final r = request();
    expect(MonthBillingPreview.decode(r, response(r)).outstanding, 75000);
    expect(
      () => MonthBillingPreview.decode(r, {
        ...response(r),
        'expectedOutstanding': 1,
      }),
      throwsFormatException,
    );
    final c = command();
    expect(
      c.verifyReceipt(fixture.owner, receipt(c)),
      DateTime.utc(2026, 12, 1),
    );
    expect(
      () =>
          c.verifyReceipt(fixture.owner, {...receipt(c), 'invoicesCreated': 3}),
      throwsFormatException,
    );
  });
  test('interrupted month archive cannot create duplicate invoices', () async {
    final disk = recovery.PendingDeleteFailureStorage();
    final config = storage.config('abcdefghijklmnopqrst');
    final first = PendingMonthActivationStore(config, disk);
    final original = command();
    await first.stage(fixture.owner, original);
    await expectLater(
      first.resolve(fixture.owner, original, receipt(original)),
      throwsStateError,
    );
    expect(disk.values.length, 2);
    final reopened = PendingMonthActivationStore(config, disk);
    await expectLater(
      reopened.resolve(fixture.owner, original, {
        ...receipt(original),
        'activatedAt': '2026-12-02T00:00:00Z',
      }),
      throwsStateError,
    );
    expect((await reopened.load(fixture.owner))?.payload, original.payload);
    await reopened.resolve(fixture.owner, original, receipt(original));
    expect(await reopened.load(fixture.owner), isNull);
    expect(disk.values.keys.single, contains('.receipt.'));
    await expectLater(
      reopened.stage(fixture.owner, original),
      throwsStateError,
    );
  });

  test('lost response preserves exact month request', () async {
    final controller = SessionController(recovery.RecoveryGateway());
    addTearDown(controller.dispose);
    await session.login(controller);
    final store = PendingMonthActivationStore(
      storage.config('abcdefghijklmnopqrst'),
      storage.MemoryStorage(),
    );
    final original = command();
    var calls = 0;
    final coord = MonthActivationCoordinator(controller, store, (
      account,
      c,
    ) async {
      expect(c.payload, original.payload);
      calls++;
      if (calls == 1) throw StateError('Lost response');
      return receipt(c);
    });
    await expectLater(
      coord.save(original),
      throwsA(isA<WriteOutcomeUnknown>()),
    );
    await controller.revalidate();
    expect((await store.load(fixture.owner))?.payload, original.payload);
    expect(await coord.retry(original), DateTime.utc(2026, 12, 1));
    expect(await store.load(fixture.owner), isNull);
  });
}
