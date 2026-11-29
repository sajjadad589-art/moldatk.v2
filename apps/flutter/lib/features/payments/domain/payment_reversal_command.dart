import 'dart:math';

import '../../auth/domain/operator_account.dart';
import '../../subscribers/domain/subscriber_detail.dart';
import 'payment_command.dart';

/// Reversal of the exact original verified payment, not an arbitrary amount.
class PaymentReversalCommand {
  PaymentReversalCommand._(this.original, this.payload);

  final PaymentCommand original;
  final Map<String, Object?> payload;

  factory PaymentReversalCommand.prepare({
    required OperatorAccount account,
    required PaymentCommand original,
    required Object? status,
    required SubscriberDetail current,
    required String reason,
  }) {
    original.assertAccount(account);
    final note = reason.trim();
    if (status is! Map ||
        status['state'] != 'committed' ||
        status['requestId'] != original.payload['requestId'] ||
        current.subscriber.generatorId != account.generatorId ||
        current.subscriber.id != original.payload['subscriberId'] ||
        current.syncEpoch != original.epoch ||
        current.updatedAt == null ||
        current.activeMonth != original.payload['expectedMonth'] ||
        current.hasMore ||
        current.amountDue != original.plan.debtAfter ||
        note.isEmpty ||
        note.runes.length > 500) {
      throw const FormatException('Reversal cannot be verified');
    }
    final receipt = VerifiedPaymentReceipt.decode(
      status['receipt'],
      command: original,
    );
    final ledger = original.payload['expectedLedger'] as List;
    if (ledger.length != current.invoices.length) {
      throw const FormatException('Invoice history changed');
    }
    for (final entry in ledger) {
      final matches = current.invoices.where((i) => i.id == entry['id']);
      if (matches.length != 1) {
        throw const FormatException('Invoice history changed');
      }
      final invoice = matches.single;
      final allocation = original.plan.allocations.where(
        (a) => a.invoiceId == invoice.id,
      );
      final amount = allocation.isEmpty ? 0 : allocation.single.amount;
      if (amount > 0 && entry['paid'] != 0) {
        throw const FormatException('Earlier payment requires review');
      }
      final paid = (entry['paid'] as int) + amount;
      final remaining = (entry['remaining'] as int) - amount;
      final expectedStatus = amount == 0
          ? entry['status']
          : remaining == 0
          ? 'paid'
          : 'partial';
      if (invoice.month != entry['month'] ||
          invoice.total != entry['total'] ||
          invoice.paid != paid ||
          invoice.remaining != remaining ||
          invoice.status != expectedStatus) {
        throw const FormatException('Invoice history changed');
      }
    }
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final requestId =
        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
    return PaymentReversalCommand._(
      original,
      Map.unmodifiable({
        'requestId': requestId,
        'paymentId': receipt.paymentId,
        'reason': note,
        'expectedUpdatedAt': current.updatedAt,
      }),
    );
  }

  Map<String, Object?> toRecoveryJson() => Map.unmodifiable({
    'v': 1,
    'original': original.toRecoveryJson(),
    'payload': payload,
  });

  /// Restoration never grants authorization to dispatch.
  factory PaymentReversalCommand.restore(
    Object? value, {
    required OperatorAccount account,
  }) {
    if (value is! Map ||
        value['v'] != 1 ||
        value['payload'] is! Map) {
      throw const FormatException('Invalid stored reversal');
    }
    final original = PaymentCommand.restore(
      value['original'],
      account: account,
    );
    final p = value['payload'] as Map;
    final id = p['requestId'];
    final reason = p['reason'];
    final version = p['expectedUpdatedAt'];
    if (p.length != 4 ||
        id is! String ||
        !RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(id) ||
        p['paymentId'] != 'flutter-pay-${original.payload['requestId']}' ||
        reason is! String ||
        reason.trim() != reason ||
        reason.isEmpty ||
        reason.runes.length > 500 ||
        version is! String ||
        DateTime.tryParse(version) == null ||
        !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(version)) {
      throw const FormatException('Invalid stored reversal payload');
    }
    return PaymentReversalCommand._(
      original,
      Map.unmodifiable(Map<String, Object?>.from(p)),
    );
  }

  Map<String, String> get headers => original.headers;

  Map<String, Object?> get arguments => Map.unmodifiable({
    'p_command': payload,
    'p_expected_epoch': original.epoch,
  });

  void assertAccount(OperatorAccount account) =>
      original.assertAccount(account);

  bool verifyReceipt(Object? response) {
    if (response is! Map ||
        response['ok'] != true ||
        response['requestId'] != payload['requestId'] ||
        response['generatorId'] != original.generatorId ||
        response['subscriberId'] != original.payload['subscriberId'] ||
        response['paymentId'] != payload['paymentId'] ||
        response['reversedAmount'] is! int ||
        response['reversedAmount'] != original.plan.received ||
        response['debtAfter'] is! int ||
        response['debtAfter'] != original.plan.debtBefore ||
        response['replayed'] is! bool) {
      throw const FormatException('Invalid reversal receipt');
    }
    return response['replayed'] as bool;
  }
}
