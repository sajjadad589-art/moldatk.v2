import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/session_controller.dart';
import 'package:moldatk_flutter/features/settings/data/pending_empty_active_tariff_store.dart';
import 'package:moldatk_flutter/features/settings/domain/empty_active_tariff_coordinator.dart';
import 'package:moldatk_flutter/features/settings/domain/empty_active_tariff_command.dart';
import 'package:moldatk_flutter/features/settings/domain/unpaid_active_tariff_preview.dart';

import 'active_tariff_preview_request_test.dart' as fixture;
import 'payment_command_test.dart' as account;
import 'payment_recovery_coordinator_test.dart' as recovery;
import 'secure_session_store_test.dart' as storage;
import 'session_controller_test.dart' as session;

void main() {
  test('unpaid tariff command retains confirmed totals across recovery', () {
    final request = fixture.request();
    final response = <String, Object?>{
      'ok': true,
      'previewOnly': true,
      'generatorId': request.generatorId,
      'epoch': request.epoch,
      'activeMonth': request.payload['expectedActiveMonth'],
      'prices': request.payload['prices'],
      'subscribers': 2,
      'oldOutstanding': 50000,
      'newOutstanding': 60000,
      'ledgerFingerprint': List.filled(64, 'a').join(),
    };
    final preview = UnpaidActiveTariffPreview.decode(request, response);
    final command = EmptyActiveTariffCommand.prepareUnpaid(
      account.owner,
      preview,
    );
    final restored = EmptyActiveTariffCommand.restore(
      command.toRecoveryJson(),
      account: account.owner,
    );
    expect(restored.isUnpaid, isTrue);
    expect(restored.payload, command.payload);
    expect(restored.expectedTotals, command.expectedTotals);
    final receipt = <String, Object?>{
      'ok': true,
      'generatorId': request.generatorId,
      'epoch': request.epoch,
      'requestId': command.payload['requestId'],
      'activeMonth': request.payload['expectedActiveMonth'],
      'prices': request.payload['prices'],
      'invoicesChanged': 2,
      'oldOutstanding': 50000,
      'newOutstanding': 60000,
      'updatedAt': '2026-11-29T00:00:00Z',
      'replayed': true,
    };
    expect(
      restored.verifyReceipt(account.owner, receipt),
      DateTime.utc(2026, 11, 29),
    );
    expect(
      () => restored.verifyReceipt(account.owner, {
        ...receipt,
        'newOutstanding': 1,
      }),
      throwsFormatException,
    );
    expect(
      () =>
          UnpaidActiveTariffPreview.decode(request, {...response, 'plan': []}),
      throwsFormatException,
    );
  });

  test('unpaid repricing lost reply recovers exact original request', () async {
    final controller = SessionController(recovery.RecoveryGateway());
    addTearDown(controller.dispose);
    await session.login(controller);
    final store = PendingEmptyActiveTariffStore(
      storage.config('abcdefghijklmnopqrst'),
      storage.MemoryStorage(),
    );
    final request = fixture.request();
    final preview = UnpaidActiveTariffPreview.decode(request, {
      'ok': true,
      'previewOnly': true,
      'generatorId': request.generatorId,
      'epoch': request.epoch,
      'activeMonth': request.payload['expectedActiveMonth'],
      'prices': request.payload['prices'],
      'subscribers': 2,
      'oldOutstanding': 50000,
      'newOutstanding': 60000,
      'ledgerFingerprint': List.filled(64, 'a').join(),
    });
    final original = EmptyActiveTariffCommand.prepareUnpaid(
      account.owner,
      preview,
    );
    var calls = 0;
    final coordinator = EmptyActiveTariffCoordinator(controller, store, (
      _,
      c,
    ) async {
      expect(c.payload, original.payload);
      expect(c.expectedTotals, original.expectedTotals);
      if (++calls == 1) throw StateError('Lost response');
      return {
        'ok': true,
        'generatorId': c.generatorId,
        'epoch': c.epoch,
        'requestId': c.payload['requestId'],
        'activeMonth': request.payload['expectedActiveMonth'],
        'prices': request.payload['prices'],
        'invoicesChanged': 2,
        'oldOutstanding': 50000,
        'newOutstanding': 60000,
        'updatedAt': '2026-11-29T00:00:00Z',
        'replayed': true,
      };
    });
    await expectLater(
      coordinator.save(original),
      throwsA(isA<WriteOutcomeUnknown>()),
    );
    await controller.revalidate();
    final pending = await store.load(account.owner);
    expect(pending?.toRecoveryJson(), original.toRecoveryJson());
    expect(await coordinator.retry(pending!), DateTime.utc(2026, 11, 29));
    expect(await store.load(account.owner), isNull);
    expect(calls, 2);
  });
}
