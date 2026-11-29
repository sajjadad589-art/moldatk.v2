import 'dart:math';

import '../../auth/domain/operator_account.dart';
import 'active_tariff_preview_request.dart';
import 'unpaid_active_tariff_preview.dart';

/// The fixture write is restricted to accounts without financial history.
class EmptyActiveTariffCommand {
  EmptyActiveTariffCommand._(
    this.actorId,
    this.generatorId,
    this.epoch,
    this.payload,
    this.expectedTotals,
  );

  final String actorId;
  final String generatorId;
  final int epoch;
  final Map<String, Object?> payload;
  final Map<String, int>? expectedTotals;
  bool get isUnpaid => expectedTotals != null;

  factory EmptyActiveTariffCommand.prepare(
    OperatorAccount account,
    ActiveTariffPreview preview,
  ) {
    final request = preview.request;
    request.assertAccount(account);
    if (preview.financialReviewRequired) {
      throw StateError('Financial review required');
    }
    return _prepare(account, request, preview.tariffFingerprint);
  }

  factory EmptyActiveTariffCommand.prepareUnpaid(
    OperatorAccount account,
    UnpaidActiveTariffPreview preview,
  ) {
    preview.assertAccount(account);
    return _prepare(
      account,
      preview.request,
      preview.ledgerFingerprint,
      totals: {
        'subscribers': preview.subscribers,
        'oldOutstanding': preview.oldOutstanding,
        'newOutstanding': preview.newOutstanding,
      },
    );
  }

  static EmptyActiveTariffCommand _prepare(
    OperatorAccount account,
    ActiveTariffPreviewRequest request,
    String fingerprint, {
    Map<String, int>? totals,
  }) {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final id =
        '${h.substring(0, 8)}-${h.substring(8, 12)}-'
        '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
    return EmptyActiveTariffCommand.restore({
      'v': 1,
      'actorId': account.userId,
      'generatorId': account.generatorId,
      'epoch': request.epoch,
      'expectedTotals': ?totals,
      'payload': {
        'requestId': id,
        'previewCommand': request.payload,
        if (totals == null) 'tariffFingerprint': fingerprint,
        if (totals != null) 'ledgerFingerprint': fingerprint,
      },
    }, account: account);
  }

  factory EmptyActiveTariffCommand.restore(
    Object? value, {
    required OperatorAccount account,
  }) {
    if (value is! Map ||
        value['v'] != 1 ||
        account.role != OperatorRole.owner ||
        value['actorId'] != account.userId ||
        value['generatorId'] != account.generatorId ||
        value['epoch'] is! int ||
        (value['epoch'] as int) < 0 ||
        value['payload'] is! Map) {
      throw const FormatException('Invalid active tariff edit scope');
    }
    final p = value['payload'] as Map;
    final id = p['requestId'];
    Map<String, int>? totals;
    if (value.containsKey('expectedTotals')) {
      final rawTotals = value['expectedTotals'];
      if (rawTotals is! Map ||
          rawTotals.length != 3 ||
          rawTotals['subscribers'] is! int ||
          rawTotals['oldOutstanding'] is! int ||
          rawTotals['newOutstanding'] is! int ||
          (rawTotals['subscribers'] as int) < 1 ||
          (rawTotals['subscribers'] as int) > 10000 ||
          (rawTotals['oldOutstanding'] as int) < 0 ||
          (rawTotals['newOutstanding'] as int) < 0 ||
          (rawTotals['oldOutstanding'] as int) > 9000000000000000000 ||
          (rawTotals['newOutstanding'] as int) > 9000000000000000000) {
        throw const FormatException('Invalid confirmed totals');
      }
      totals = Map.unmodifiable(Map<String, int>.from(rawTotals));
    }
    final fingerprintKey = totals == null
        ? 'tariffFingerprint'
        : 'ledgerFingerprint';
    final fingerprint = p[fingerprintKey];
    final raw = p['previewCommand'];
    if (p.length != 3 ||
        id is! String ||
        !RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(id) ||
        fingerprint is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(fingerprint) ||
        raw is! Map ||
        raw.length != 3 ||
        raw['expectedActiveMonth'] is! String ||
        !RegExp(
          r'^[0-9]{4}-(0[1-9]|1[0-2])$',
        ).hasMatch(raw['expectedActiveMonth'] as String)) {
      throw const FormatException('Invalid active tariff edit payload');
    }
    Map<String, Object?> prices(Object? input) {
      if (input is! Map || input.isEmpty || input.length > 50) {
        throw const FormatException('Invalid active tariff prices');
      }
      final checked = <String, Object?>{};
      for (final entry in input.entries) {
        final k = entry.key;
        final v = entry.value;
        if (k is! String ||
            k.isEmpty ||
            k.length > 200 ||
            v is! Map ||
            v.length != 2) {
          throw const FormatException('Invalid tier');
        }
        final rate = v['pricePerAmpere'];
        final fee = v['fixedFee'];
        if (rate is! int ||
            fee is! int ||
            rate < 0 ||
            fee < 0 ||
            rate > 999999999 ||
            fee > 999999999) {
          throw const FormatException('Invalid rate');
        }
        checked[k] = Map.unmodifiable({
          'pricePerAmpere': rate,
          'fixedFee': fee,
        });
      }
      return Map.unmodifiable(checked);
    }

    final old = prices(raw['expectedPrices']);
    final next = prices(raw['prices']);
    if (old.length != next.length ||
        old.keys.any((key) => !next.containsKey(key))) {
      throw const FormatException('Tier scope changed');
    }
    return EmptyActiveTariffCommand._(
      account.userId,
      account.generatorId,
      value['epoch'] as int,
      Map.unmodifiable({
        'requestId': id,
        'previewCommand': Map.unmodifiable({
          'expectedActiveMonth': raw['expectedActiveMonth'],
          'expectedPrices': old,
          'prices': next,
        }),
        fingerprintKey: fingerprint,
      }),
      totals,
    );
  }

  void assertAccount(OperatorAccount account) {
    if (account.role != OperatorRole.owner ||
        account.userId != actorId ||
        account.generatorId != generatorId) {
      throw StateError('Active tariff account mismatch');
    }
  }

  Map<String, Object?> toRecoveryJson() => {
    'v': 1,
    'actorId': actorId,
    'generatorId': generatorId,
    'epoch': epoch,
    if (expectedTotals != null) 'expectedTotals': expectedTotals,
    'payload': payload,
  };

  Map<String, String> get headers => {'x-moldatk-sync-epoch': epoch.toString()};
  Map<String, Object?> get arguments => {
    'p_command': payload,
    'p_expected_epoch': epoch,
  };

  DateTime verifyReceipt(OperatorAccount account, Object? value) {
    assertAccount(account);
    final request = payload['previewCommand'] as Map;
    if (value is! Map ||
        value['ok'] != true ||
        value['generatorId'] != generatorId ||
        value['epoch'] != epoch ||
        value['requestId'] != payload['requestId'] ||
        value['activeMonth'] != request['expectedActiveMonth'] ||
        value['invoicesChanged'] != (expectedTotals?['subscribers'] ?? 0) ||
        (isUnpaid &&
            (value['oldOutstanding'] != expectedTotals!['oldOutstanding'] ||
                value['newOutstanding'] !=
                    expectedTotals!['newOutstanding'])) ||
        value['replayed'] is! bool ||
        value['updatedAt'] is! String ||
        !RegExp(
          r'(Z|[+-]\d{2}:\d{2})$',
        ).hasMatch(value['updatedAt'] as String)) {
      throw const FormatException('Invalid active tariff edit receipt');
    }
    final expected = request['prices'] as Map;
    final actual = value['prices'];
    if (actual is! Map || actual.length != expected.length) {
      throw const FormatException('Invalid receipt prices');
    }
    for (final key in expected.keys) {
      final a = expected[key] as Map;
      final b = actual[key];
      if (b is! Map ||
          b.length != 2 ||
          b['pricePerAmpere'] != a['pricePerAmpere'] ||
          b['fixedFee'] != a['fixedFee']) {
        throw const FormatException('Receipt price mismatch');
      }
    }
    return DateTime.parse(value['updatedAt'] as String);
  }
}
