import '../../auth/domain/operator_account.dart';
import 'active_tariff_preview_request.dart';

/// Aggregate projection from the fixture. Never exposes the private row plan.
class UnpaidActiveTariffPreview {
  const UnpaidActiveTariffPreview._(
    this.request,
    this.ledgerFingerprint,
    this.subscribers,
    this.oldOutstanding,
    this.newOutstanding,
  );

  final ActiveTariffPreviewRequest request;
  final String ledgerFingerprint;
  final int subscribers;
  final int oldOutstanding;
  final int newOutstanding;

  factory UnpaidActiveTariffPreview.decode(
    ActiveTariffPreviewRequest request,
    Object? value,
  ) {
    if (value is! Map ||
        value.length != 10 ||
        value['ok'] != true ||
        value['previewOnly'] != true ||
        value['generatorId'] != request.generatorId ||
        value['epoch'] != request.epoch ||
        value['activeMonth'] != request.payload['expectedActiveMonth'] ||
        value['ledgerFingerprint'] is! String ||
        !RegExp(
          r'^[0-9a-f]{64}$',
        ).hasMatch(value['ledgerFingerprint'] as String)) {
      throw const FormatException('Invalid unpaid tariff projection');
    }
    final expected = request.payload['prices'] as Map;
    final actual = value['prices'];
    if (actual is! Map || actual.length != expected.length) {
      throw const FormatException('Projection price mismatch');
    }
    for (final key in expected.keys) {
      final a = expected[key] as Map;
      final b = actual[key];
      if (b is! Map ||
          b.length != 2 ||
          b['pricePerAmpere'] != a['pricePerAmpere'] ||
          b['fixedFee'] != a['fixedFee']) {
        throw const FormatException('Projection price mismatch');
      }
    }

    int number(String key, int limit) {
      final n = value[key];
      if (n is! int || n < 0 || n > limit) {
        throw const FormatException('Invalid projected total');
      }
      return n;
    }

    final n = number('subscribers', 10000);
    if (n == 0) throw const FormatException('Empty projection');
    return UnpaidActiveTariffPreview._(
      request,
      value['ledgerFingerprint'] as String,
      n,
      number('oldOutstanding', 9000000000000000000),
      number('newOutstanding', 9000000000000000000),
    );
  }

  void assertAccount(OperatorAccount account) =>
      request.assertAccount(account);
}
