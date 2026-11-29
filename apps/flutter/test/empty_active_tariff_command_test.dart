import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/settings/domain/active_tariff_preview_request.dart';
import 'package:moldatk_flutter/features/settings/domain/empty_active_tariff_command.dart';

import 'active_tariff_preview_request_test.dart' as fixture;
import 'payment_command_test.dart' as account;

ActiveTariffPreview preview({int subscribers = 0}) {
  final request = fixture.request();
  return ActiveTariffPreview.decode(request, {
    'ok': true,
    'previewOnly': true,
    'writeEnabled': false,
    'generatorId': request.generatorId,
    'epoch': request.epoch,
    'activeMonth': request.payload['expectedActiveMonth'],
    'tariffFingerprint': List.filled(64, 'a').join(),
    'expectedPrices': request.payload['expectedPrices'],
    'prices': request.payload['prices'],
    'subscribers': subscribers,
    'currentInvoices': 0,
    'currentAccounts': 0,
    'currentPaid': 0,
    'currentOutstanding': 0,
    'financialReviewRequired': subscribers > 0,
  });
}

void main() {
  test('empty edit blocks populated account and binds receipt', () {
    expect(
      () => EmptyActiveTariffCommand.prepare(
        account.owner,
        preview(subscribers: 1),
      ),
      throwsStateError,
    );
    final command = EmptyActiveTariffCommand.prepare(
      account.owner,
      preview(),
    );
    final request = command.payload['previewCommand'] as Map;
    final receipt = <String, Object?>{
      'ok': true,
      'generatorId': command.generatorId,
      'epoch': command.epoch,
      'requestId': command.payload['requestId'],
      'activeMonth': request['expectedActiveMonth'],
      'prices': request['prices'],
      'invoicesChanged': 0,
      'replayed': false,
      'updatedAt': '2026-11-29T00:00:00Z',
    };
    expect(
      command.verifyReceipt(account.owner, receipt),
      DateTime.utc(2026, 11, 29),
    );
    expect(
      () => command.verifyReceipt(account.owner, {
        ...receipt,
        'invoicesChanged': 1,
      }),
      throwsFormatException,
    );
    final restored = EmptyActiveTariffCommand.restore(
      command.toRecoveryJson(),
      account: account.owner,
    );
    expect(restored.payload, command.payload);
  });
}
