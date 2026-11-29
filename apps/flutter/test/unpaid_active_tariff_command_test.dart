import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/settings/domain/empty_active_tariff_command.dart';
import 'package:moldatk_flutter/features/settings/domain/unpaid_active_tariff_preview.dart';

import 'active_tariff_preview_request_test.dart' as fixture;
import 'payment_command_test.dart' as account;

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
      () => UnpaidActiveTariffPreview.decode(request, {
        ...response,
        'plan': [],
      }),
      throwsFormatException,
    );
  });
}
