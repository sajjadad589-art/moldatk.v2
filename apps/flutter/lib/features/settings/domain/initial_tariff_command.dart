import 'dart:math';

import '../../auth/domain/operator_account.dart';
import '../../subscribers/domain/subscriber_draft.dart';

class InitialTariffCommand {
  InitialTariffCommand._(
    this.actorId,
    this.generatorId,
    this.epoch,
    this.payload,
  );

  final String actorId;
  final String generatorId;
  final int epoch;
  final Map<String, Object?> payload;

  static const paidTypes = ['normal', 'commercial', 'golden'];
  static const labels = {
    'normal': 'نهاري',
    'commercial': 'محلات',
    'golden': 'ذهبي',
    'free': 'مجاني',
  };

  factory InitialTariffCommand.prepare({
    required OperatorAccount account,
    required SubscriberDraftContext options,
    required Map<String, int> prices,
    required DateTime now,
  }) {
    if (account.role != OperatorRole.owner ||
        options.actorId != account.userId ||
        options.generatorId != account.generatorId ||
        options.syncEpoch == null ||
        options.hasPricing ||
        options.history.isNotEmpty ||
        options.tiers.isNotEmpty) {
      throw const FormatException('Initial tariff requires empty pricing');
    }
    final local = now.toUtc().add(const Duration(hours: 3));
    final month = '${local.year}-${local.month.toString().padLeft(2, '0')}';
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final id =
        '${h.substring(0, 8)}-${h.substring(8, 12)}-'
        '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
    return InitialTariffCommand.restore({
      'v': 1,
      'actorId': account.userId,
      'generatorId': account.generatorId,
      'epoch': options.syncEpoch,
      'payload': {'requestId': id, 'month': month, 'prices': prices},
    }, account: account);
  }

  factory InitialTariffCommand.restore(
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
      throw const FormatException('Invalid initial tariff scope');
    }
    final p = value['payload'] as Map;
    final id = p['requestId'];
    final month = p['month'];
    final prices = p['prices'];
    if (p.length != 3 ||
        id is! String ||
        !RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(id) ||
        month is! String ||
        !RegExp(r'^[0-9]{4}-(0[1-9]|1[0-2])$').hasMatch(month) ||
        prices is! Map ||
        prices.length != 3) {
      throw const FormatException('Invalid initial tariff payload');
    }
    final checked = <String, int>{};
    for (final type in paidTypes) {
      final price = prices[type];
      if (price is! int || price < 1 || price > 999999999) {
        throw const FormatException('Invalid initial price');
      }
      checked[type] = price;
    }
    return InitialTariffCommand._(
      account.userId,
      account.generatorId,
      value['epoch'] as int,
      Map.unmodifiable({
        'requestId': id,
        'month': month,
        'prices': Map.unmodifiable(checked),
      }),
    );
  }

  void assertAccount(OperatorAccount account) {
    if (account.role != OperatorRole.owner ||
        account.userId != actorId ||
        account.generatorId != generatorId) {
      throw StateError('Initial tariff account mismatch');
    }
  }

  Map<String, Object?> toRecoveryJson() => {
    'v': 1,
    'actorId': actorId,
    'generatorId': generatorId,
    'epoch': epoch,
    'payload': payload,
  };
  Map<String, String> get headers => {'x-moldatk-sync-epoch': epoch.toString()};
  Map<String, Object?> get arguments => {
    'p_command': payload,
    'p_expected_epoch': epoch,
  };

  DateTime verifyReceipt(OperatorAccount account, Object? value) {
    assertAccount(account);
    if (value is! Map ||
        value['ok'] != true ||
        value['generatorId'] != generatorId ||
        value['epoch'] != epoch ||
        value['requestId'] != payload['requestId'] ||
        value['month'] != payload['month'] ||
        value['invoicesCreated'] != 0 ||
        value['replayed'] is! bool ||
        value['createdAt'] is! String ||
        !RegExp(
          r'(Z|[+-]\d{2}:\d{2})$',
        ).hasMatch(value['createdAt'] as String) ||
        value['tiers'] is! List ||
        (value['tiers'] as List).length != 4 ||
        value['prices'] is! Map ||
        (value['prices'] as Map).length != 3) {
      throw const FormatException('Invalid initial tariff receipt');
    }
    final prices = payload['prices'] as Map;
    final received = value['prices'] as Map;
    for (final type in paidTypes) {
      if (received[type] != prices[type]) {
        throw const FormatException('Receipt price mismatch');
      }
    }
    final seen = <String>{};
    for (final row in value['tiers'] as List) {
      if (row is! Map || row['type'] is! String) {
        throw const FormatException('Invalid tier receipt');
      }
      final type = row['type'] as String;
      if (!labels.containsKey(type) ||
          !seen.add(type) ||
          row['id'] != 'tier-$type' ||
          row['nameAr'] != labels[type] ||
          row['fixedFee'] != 0 ||
          row['pricePerAmpere'] != (type == 'free' ? 0 : prices[type])) {
        throw const FormatException('Tier receipt mismatch');
      }
    }
    return DateTime.parse(value['createdAt'] as String);
  }
}
