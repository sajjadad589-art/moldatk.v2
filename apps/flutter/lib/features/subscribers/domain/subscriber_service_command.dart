import 'dart:math';

import '../../auth/domain/operator_account.dart';
import 'service_edit_plan.dart';
import 'subscriber_detail.dart';
import 'subscriber_draft.dart';
import 'subscriber_service_preview.dart';

/// Exact, immutable request for the restricted unpaid service edit RPC.
class SubscriberServiceCommand {
  SubscriberServiceCommand._(
    this.actorId,
    this.generatorId,
    this.epoch,
    this.payload,
    this.plan,
  );

  final String actorId;
  final String generatorId;
  final int epoch;
  final Map<String, Object?> payload;
  final ServiceEditPlan plan;

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );
  static final _month = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');
  static bool _zoned(Object? value) =>
      value is String &&
      DateTime.tryParse(value) != null &&
      RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(value);

  factory SubscriberServiceCommand.prepare({
    required OperatorAccount account,
    required SubscriberDetail detail,
    required SubscriberDraftContext options,
    required SubscriberServicePreview preview,
  }) {
    final checked = SubscriberServicePreview.prepare(
      account: account,
      detail: detail,
      options: options,
      tierId: preview.tier.id,
      amperes: preview.amperes,
      discountHalfAmperes: preview.discountHalfAmperes,
    );
    if (checked.plan.totalOutstanding != preview.plan.totalOutstanding ||
        checked.plan.newCurrentTotal != preview.plan.newCurrentTotal ||
        !checked.plan.reprice ||
        checked.plan.currentPaid != 0 ||
        detail.tier == 'free' ||
        checked.tier.type == 'free' ||
        detail.invoices
                .singleWhere((i) => i.id == checked.plan.currentInvoiceId)
                .status !=
            'unpaid') {
      throw const FormatException('Protected service edit');
    }
    final tariff = options.history
        .singleWhere(
          (h) =>
              h.tierId == checked.tier.id &&
              h.tariff.monthId == options.currentMonth &&
              h.tariff.tier == checked.tier.type,
        )
        .tariff;
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final id =
        '${h.substring(0, 8)}-${h.substring(8, 12)}-'
        '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
    final rows = detail.invoices.toList()
      ..sort((a, b) {
        final byMonth = a.month.compareTo(b.month);
        return byMonth == 0 ? a.id.compareTo(b.id) : byMonth;
      });
    return SubscriberServiceCommand.restore({
      'v': 1,
      'actorId': account.userId,
      'generatorId': account.generatorId,
      'epoch': options.syncEpoch,
      'payload': {
        'requestId': id,
        'subscriberId': detail.subscriber.id,
        'expectedUpdatedAt': detail.updatedAt,
        'month': options.currentMonth,
        'tierId': checked.tier.id,
        'amperes': checked.amperes,
        'discountHalfAmperes': checked.discountHalfAmperes,
        'expectedRate': tariff.pricePerAmpere,
        'expectedFee': tariff.fixedFee,
        'expectedDebt': checked.plan.totalOutstanding,
        'expectedLedger': [
          for (final i in rows)
            {
              'id': i.id,
              'month': i.month,
              'status': i.status,
              'total': i.total,
              'paid': i.paid,
              'remaining': i.remaining,
              'notes': i.notes,
            },
        ],
      },
    }, account: account);
  }

  factory SubscriberServiceCommand.restore(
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
      throw const FormatException('Invalid stored service request');
    }
    final p = Map<String, Object?>.from(value['payload'] as Map);
    final id = p['requestId'];
    final month = p['month'];
    final sid = p['subscriberId'];
    final tier = p['tierId'];
    final amps = p['amperes'];
    final discount = p['discountHalfAmperes'];
    final rate = p['expectedRate'];
    final fee = p['expectedFee'];
    final debt = p['expectedDebt'];
    final ledger = p['expectedLedger'];
    if (p.length != 11 ||
        id is! String ||
        !_uuid.hasMatch(id) ||
        sid is! String ||
        sid.isEmpty ||
        sid.length > 200 ||
        tier is! String ||
        tier.isEmpty ||
        tier.length > 200 ||
        !_zoned(p['expectedUpdatedAt']) ||
        month is! String ||
        !_month.hasMatch(month) ||
        amps is! int ||
        amps < 1 ||
        amps > 999999 ||
        discount is! int ||
        discount < 0 ||
        discount > amps * 2 ||
        rate is! int ||
        rate < 0 ||
        rate > 999999999999 ||
        fee is! int ||
        fee < 0 ||
        fee > 999999999999 ||
        debt is! int ||
        debt < 0 ||
        ledger is! List ||
        ledger.isEmpty ||
        ledger.length > 100) {
      throw const FormatException('Invalid service payload');
    }
    final invoices = <ServiceEditInvoice>[];
    final immutable = <Map<String, Object?>>[];
    for (final raw in ledger) {
      if (raw is! Map ||
          raw.length != 7 ||
          raw['id'] is! String ||
          raw['month'] is! String ||
          raw['status'] is! String ||
          raw['total'] is! int ||
          raw['paid'] is! int ||
          raw['remaining'] is! int ||
          raw['notes'] is! String ||
          (raw['notes'] as String).length > 4000) {
        throw const FormatException('Invalid service ledger');
      }
      final row = Map<String, Object?>.from(raw);
      final invoice = ServiceEditInvoice(
        id: row['id'] as String,
        month: row['month'] as String,
        status: row['status'] as String,
        total: row['total'] as int,
        paid: row['paid'] as int,
        remaining: row['remaining'] as int,
        notes: row['notes'] as String,
      );
      if (invoices.isNotEmpty) {
        final last = invoices.last;
        if (invoice.month.compareTo(last.month) < 0 ||
            (invoice.month == last.month &&
                invoice.id.compareTo(last.id) <= 0)) {
          throw const FormatException('Unsorted service ledger');
        }
      }
      invoices.add(invoice);
      immutable.add(Map.unmodifiable(row));
    }
    final plan = ServiceEditPlan.calculate(
      currentMonth: month,
      existingTier: 'normal',
      newTier: 'normal',
      amperes: amps,
      discountHalfAmperes: discount,
      pricePerAmpere: rate,
      fixedFee: fee,
      completeHistory: true,
      invoices: invoices,
    );
    if (!plan.reprice ||
        plan.currentPaid != 0 ||
        plan.newCurrentTotal <= 0 ||
        plan.totalOutstanding != debt ||
        invoices.singleWhere((i) => i.id == plan.currentInvoiceId).status !=
            'unpaid') {
      throw const FormatException('Invalid restored service plan');
    }
    p['expectedLedger'] = List.unmodifiable(immutable);
    return SubscriberServiceCommand._(
      account.userId,
      account.generatorId,
      value['epoch'] as int,
      Map.unmodifiable(p),
      plan,
    );
  }

  void assertAccount(OperatorAccount account) {
    if (account.role != OperatorRole.owner ||
        account.userId != actorId ||
        account.generatorId != generatorId) {
      throw StateError('Service account mismatch');
    }
  }

  Map<String, Object?> toRecoveryJson() => Map.unmodifiable({
    'v': 1,
    'actorId': actorId,
    'generatorId': generatorId,
    'epoch': epoch,
    'payload': payload,
  });
  Map<String, String> get headers =>
      Map.unmodifiable({'x-moldatk-sync-epoch': epoch.toString()});
  Map<String, Object?> get arguments =>
      Map.unmodifiable({'p_command': payload, 'p_expected_epoch': epoch});

  DateTime verifyReceipt(OperatorAccount account, Object? response) {
    assertAccount(account);
    if (response is! Map ||
        response['ok'] != true ||
        response['generatorId'] != generatorId ||
        response['subscriberId'] != payload['subscriberId'] ||
        response['requestId'] != payload['requestId'] ||
        response['amperes'] != payload['amperes'] ||
        response['discountHalfAmperes'] != payload['discountHalfAmperes'] ||
        response['tierId'] != payload['tierId'] ||
        response['debtAfter'] != plan.totalOutstanding ||
        response['currentTotal'] != plan.newCurrentTotal ||
        response['replayed'] is! bool ||
        !_zoned(response['updatedAt'])) {
      throw const FormatException('Invalid service receipt');
    }
    return DateTime.parse(response['updatedAt'] as String);
  }
}
