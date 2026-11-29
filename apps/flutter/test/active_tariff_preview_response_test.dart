import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/settings/domain/active_tariff_preview_request.dart';

import 'active_tariff_preview_request_test.dart' as fixture;

void main() {
  test('active tariff response is read-only and matches request', () {
    final request = fixture.request();
    final response = <String, Object?>{
      'ok': true,
      'previewOnly': true,
      'writeEnabled': false,
      'generatorId': request.generatorId,
      'epoch': request.epoch,
      'activeMonth': request.payload['expectedActiveMonth'],
      'tariffFingerprint': List.filled(64, 'a').join(),
      'expectedPrices': request.payload['expectedPrices'],
      'prices': request.payload['prices'],
      'subscribers': 2,
      'currentInvoices': 2,
      'currentAccounts': 2,
      'currentPaid': 10000,
      'currentOutstanding': 20000,
      'financialReviewRequired': true,
    };
    final result = ActiveTariffPreview.decode(request, response);
    expect(result.financialReviewRequired, isTrue);
    expect(result.currentOutstanding, 20000);
    for (final change in <Map<String, Object?>>[
      {'writeEnabled': true},
      {'financialReviewRequired': false},
      {'epoch': -1},
      {'prices': <String, Object?>{}},
      {'currentPaid': -1},
    ]) {
      expect(
        () => ActiveTariffPreview.decode(request, {...response, ...change}),
        throwsFormatException,
      );
    }
  });
}
