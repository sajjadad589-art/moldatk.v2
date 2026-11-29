import 'dart:math';

import '../../auth/domain/operator_account.dart';
import '../../subscribers/domain/subscriber_draft.dart';

class MonthPreviewRequest {
  MonthPreviewRequest._(
    this.actorId,
    this.generatorId,
    this.epoch,
    this.payload,
  );

  final String actorId;
  final String generatorId;
  final int epoch;
  final Map<String, Object?> payload;

  static String nextMonth(String active) {
    if (!RegExp(r'^[0-9]{4}-(0[1-9]|1[0-2])$').hasMatch(active)) {
      throw const FormatException('Invalid active month');
    }
    final d = DateTime.utc(
      int.parse(active.substring(0, 4)),
      int.parse(active.substring(5)) + 1,
    );
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
  }

  factory MonthPreviewRequest.prepare({
    required OperatorAccount account,
    required SubscriberDraftContext options,
    required Map<String, Map<String, int>> prices,
  }) {
    if (account.role != OperatorRole.owner ||
        options.actorId != account.userId ||
        options.generatorId != account.generatorId ||
        options.syncEpoch == null ||
        !options.hasPricing ||
        options.tiers.isEmpty ||
        options.tiers.length != prices.length) {
      throw const FormatException('Invalid month scope');
    }
    final types = <String>{};
    for (final tier in options.tiers) {
      final price = prices[tier.id];
      if (!types.add(tier.type) ||
          price == null ||
          (tier.type == 'free' &&
              (price['pricePerAmpere'] != 0 || price['fixedFee'] != 0)) ||
          (tier.type != 'free' && (price['pricePerAmpere'] ?? 0) <= 0)) {
        throw const FormatException('Invalid tier price');
      }
    }
    return MonthPreviewRequest.restore(account, options.syncEpoch!, {
      'expectedActiveMonth': options.currentMonth,
      'targetMonth': nextMonth(options.currentMonth),
      'prices': prices,
    });
  }

  factory MonthPreviewRequest.restore(
    OperatorAccount account,
    int epoch,
    Object? value,
  ) {
    if (account.role != OperatorRole.owner ||
        epoch < 0 ||
        value is! Map ||
        value.length != 3 ||
        value['expectedActiveMonth'] is! String ||
        value['targetMonth'] !=
            nextMonth(value['expectedActiveMonth'] as String) ||
        value['prices'] is! Map) {
      throw const FormatException('Invalid month request');
    }
    final raw = value['prices'] as Map;
    if (raw.isEmpty || raw.length > 50) {
      throw const FormatException('Invalid tier count');
    }
    final prices = <String, Object?>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      final p = entry.value;
      if (key is! String ||
          key.isEmpty ||
          key.length > 200 ||
          p is! Map ||
          p.length != 2 ||
          p['pricePerAmpere'] is! int ||
          p['fixedFee'] is! int ||
          (p['pricePerAmpere'] as int) < 0 ||
          (p['fixedFee'] as int) < 0 ||
          (p['pricePerAmpere'] as int) > 999999999 ||
          (p['fixedFee'] as int) > 999999999) {
        throw const FormatException('Invalid month price');
      }
      prices[key] = Map<String, Object?>.unmodifiable({
        'pricePerAmpere': p['pricePerAmpere'],
        'fixedFee': p['fixedFee'],
      });
    }
    return MonthPreviewRequest._(
      account.userId,
      account.generatorId,
      epoch,
      Map.unmodifiable({
        'expectedActiveMonth': value['expectedActiveMonth'],
        'targetMonth': value['targetMonth'],
        'prices': Map.unmodifiable(prices),
      }),
    );
  }

  void assertAccount(OperatorAccount account) {
    if (account.role != OperatorRole.owner ||
        actorId != account.userId ||
        generatorId != account.generatorId) {
      throw StateError('Month account mismatch');
    }
  }

  Map<String, String> get headers => {'x-moldatk-sync-epoch': epoch.toString()};
  Map<String, Object?> get arguments => {
    'p_command': payload,
    'p_expected_epoch': epoch,
  };
}

class MonthBillingPreview {
  MonthBillingPreview._(this.request, this.fields);

  final MonthPreviewRequest request;
  final Map<String, Object?> fields;
  String get month => fields['targetMonth'] as String;
  int get subscribers => fields['subscribers'] as int;
  int get exempted => fields['exempted'] as int;
  int get zeroCharge => fields['zeroCharge'] as int;
  int get charges => fields['newCharges'] as int;
  int get carried => fields['carriedDebt'] as int;
  int get discounts => fields['discounts'] as int;
  int get outstanding => fields['expectedOutstanding'] as int;

  factory MonthBillingPreview.decode(
    MonthPreviewRequest request,
    Object? value,
  ) {
    if (value is! Map ||
        value.length != 15 ||
        value['ok'] != true ||
        value['previewOnly'] != true ||
        value['generatorId'] != request.generatorId ||
        value['epoch'] != request.epoch ||
        value['activeMonth'] != request.payload['expectedActiveMonth'] ||
        value['targetMonth'] != request.payload['targetMonth'] ||
        value['snapshotFingerprint'] is! String ||
        !RegExp(
          r'^[0-9a-f]{64}$',
        ).hasMatch(value['snapshotFingerprint'] as String)) {
      throw const FormatException('Invalid month preview');
    }
    int number(String k, int max) {
      final v = value[k];
      if (v is! int || v < 0 || v > max) {
        throw const FormatException('Invalid preview total');
      }
      return v;
    }

    final n = number('subscribers', 10000);
    final free = number('exempted', n);
    final zero = number('zeroCharge', n - free);
    final charges = number('newCharges', 9000000000000000000);
    final carried = number('carriedDebt', 9000000000000000000);
    number('discounts', 9000000000000000000);
    final outstanding = number('expectedOutstanding', 9000000000000000000);
    if (outstanding - charges != carried || free + zero > n) {
      throw const FormatException('Invalid preview debt');
    }
    final prices = request.payload['prices'] as Map;
    final returned = value['prices'];
    if (returned is! Map || returned.length != prices.length) {
      throw const FormatException('Price mismatch');
    }
    for (final key in prices.keys) {
      final a = prices[key] as Map;
      final b = returned[key];
      if (b is! Map ||
          b.length != 2 ||
          a['pricePerAmpere'] != b['pricePerAmpere'] ||
          a['fixedFee'] != b['fixedFee']) {
        throw const FormatException('Price mismatch');
      }
    }
    return MonthBillingPreview._(
      request,
      Map.unmodifiable({...Map<String, Object?>.from(value), 'prices': prices}),
    );
  }
}

class MonthActivationCommand {
  MonthActivationCommand._(this.preview, this.payload);

  final MonthBillingPreview preview;
  final Map<String, Object?> payload;
  int get epoch => preview.request.epoch;

  factory MonthActivationCommand.prepare(
    OperatorAccount account,
    MonthBillingPreview preview,
  ) {
    preview.request.assertAccount(account);
    if (preview.zeroCharge != 0) {
      throw StateError('Zero charge requires review');
    }
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final id =
        '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
    return MonthActivationCommand._(
      preview,
      Map.unmodifiable({
        'requestId': id,
        'previewCommand': preview.request.payload,
        'expectedPreview': preview.fields,
      }),
    );
  }

  factory MonthActivationCommand.restore(
    Object? value, {
    required OperatorAccount account,
  }) {
    if (value is! Map ||
        value['v'] != 1 ||
        value['actorId'] != account.userId ||
        value['generatorId'] != account.generatorId ||
        value['epoch'] is! int ||
        value['payload'] is! Map) {
      throw const FormatException('Invalid stored activation');
    }
    final p = value['payload'] as Map;
    if (p.length != 3 ||
        p['requestId'] is! String ||
        !RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(p['requestId'] as String)) {
      throw const FormatException('Invalid activation ID');
    }
    final request = MonthPreviewRequest.restore(
      account,
      value['epoch'] as int,
      p['previewCommand'],
    );
    final preview = MonthBillingPreview.decode(request, p['expectedPreview']);
    if (preview.zeroCharge != 0) {
      throw const FormatException('Invalid stored charge');
    }
    return MonthActivationCommand._(
      preview,
      Map.unmodifiable({
        'requestId': p['requestId'],
        'previewCommand': request.payload,
        'expectedPreview': preview.fields,
      }),
    );
  }

  void assertAccount(OperatorAccount account) =>
      preview.request.assertAccount(account);
  Map<String, Object?> toRecoveryJson() => {
    'v': 1,
    'actorId': preview.request.actorId,
    'generatorId': preview.request.generatorId,
    'epoch': epoch,
    'payload': payload,
  };
  Map<String, String> get headers => preview.request.headers;
  Map<String, Object?> get arguments => {
    'p_command': payload,
    'p_expected_epoch': epoch,
  };

  DateTime verifyReceipt(OperatorAccount account, Object? value) {
    assertAccount(account);
    if (value is! Map ||
        value['ok'] != true ||
        value['generatorId'] != account.generatorId ||
        value['epoch'] != epoch ||
        value['requestId'] != payload['requestId'] ||
        value['targetMonth'] != preview.month ||
        value['invoicesCreated'] != preview.subscribers ||
        value['newCharges'] != preview.charges ||
        value['discounts'] != preview.discounts ||
        value['carriedDebt'] != preview.carried ||
        value['expectedOutstanding'] != preview.outstanding ||
        value['replayed'] is! bool ||
        value['activatedAt'] is! String ||
        !RegExp(
          r'(Z|[+-]\d{2}:\d{2})$',
        ).hasMatch(value['activatedAt'] as String)) {
      throw const FormatException('Invalid activation receipt');
    }
    return DateTime.parse(value['activatedAt'] as String);
  }
}
