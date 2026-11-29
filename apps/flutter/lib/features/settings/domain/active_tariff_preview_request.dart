import '../../auth/domain/operator_account.dart';
import '../../subscribers/domain/subscriber_draft.dart';

/// Read-only request. The server must revalidate the active tariff and ledger.
class ActiveTariffPreviewRequest {
  ActiveTariffPreviewRequest._(
    this.actorId,
    this.generatorId,
    this.epoch,
    this.payload,
  );

  final String actorId;
  final String generatorId;
  final int epoch;
  final Map<String, Object?> payload;

  factory ActiveTariffPreviewRequest.prepare({
    required OperatorAccount account,
    required SubscriberDraftContext options,
    required Map<String, Map<String, int>> prices,
  }) {
    final epoch = options.syncEpoch;
    if (account.role != OperatorRole.owner ||
        options.actorId != account.userId ||
        options.generatorId != account.generatorId ||
        epoch == null ||
        epoch < 0 ||
        !options.hasPricing ||
        !RegExp(r'^[0-9]{4}-(0[1-9]|1[0-2])$').hasMatch(options.currentMonth) ||
        options.tiers.isEmpty ||
        options.tiers.length > 50 ||
        prices.length != options.tiers.length) {
      throw const FormatException('Invalid active tariff scope');
    }

    final previous = <String, Map<String, int>>{};
    final proposed = <String, Map<String, int>>{};
    final types = <String>{};
    var changed = false;
    for (final tier in options.tiers) {
      if (tier.id.isEmpty ||
          tier.id.length > 200 ||
          previous.containsKey(tier.id) ||
          !const {'normal', 'commercial', 'golden', 'free', 'custom'}
              .contains(tier.type) ||
          !types.add(tier.type)) {
        throw const FormatException('Ambiguous active tier');
      }
      final matching = options.history.where(
        (row) =>
            row.tierId == tier.id &&
            row.tariff.monthId == options.currentMonth &&
            row.tariff.tier == tier.type,
      );
      if (matching.length != 1) {
        throw const FormatException('Missing authoritative active price');
      }
      final old = matching.single.tariff;
      final before = _checked(tier.type, {
        'pricePerAmpere': old.pricePerAmpere,
        'fixedFee': old.fixedFee,
      });
      final after = _checked(tier.type, prices[tier.id]);
      previous[tier.id] = before;
      proposed[tier.id] = after;
      if (before['pricePerAmpere'] != after['pricePerAmpere'] ||
          before['fixedFee'] != after['fixedFee']) {
        changed = true;
      }
    }
    if (!changed) {
      throw const FormatException('No active tariff changes');
    }
    return ActiveTariffPreviewRequest._(
      account.userId,
      account.generatorId,
      epoch,
      Map.unmodifiable({
        'expectedActiveMonth': options.currentMonth,
        'expectedPrices': Map.unmodifiable(previous),
        'prices': Map.unmodifiable(proposed),
      }),
    );
  }

  static Map<String, int> _checked(String type, Map<String, int>? price) {
    final rate = price?['pricePerAmpere'];
    final fee = price?['fixedFee'];
    if (price == null ||
        price.length != 2 ||
        rate == null ||
        fee == null ||
        rate < 0 ||
        rate > 999999999 ||
        fee < 0 ||
        fee > 999999999 ||
        (type == 'free' ? rate != 0 || fee != 0 : rate == 0)) {
      throw const FormatException('Invalid active tier price');
    }
    return Map.unmodifiable({'pricePerAmpere': rate, 'fixedFee': fee});
  }

  void assertAccount(OperatorAccount account) {
    if (account.role != OperatorRole.owner ||
        account.userId != actorId ||
        account.generatorId != generatorId) {
      throw StateError('Active tariff account mismatch');
    }
  }

  Map<String, String> get headers => {'x-moldatk-sync-epoch': epoch.toString()};
  Map<String, Object?> get arguments => {
    'p_command': payload,
    'p_expected_epoch': epoch,
  };
}
