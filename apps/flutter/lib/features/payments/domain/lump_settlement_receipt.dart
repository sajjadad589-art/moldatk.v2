import 'lump_settlement_plan.dart';

/// Decodes a confirmed settlement status, not an ordinary payment receipt.
/// Does not collect, print, or authorize any server operation.
class LumpSettlementReceipt {
  const LumpSettlementReceipt._({
    required this.receiptNumber,
    required this.receivedAt,
    required this.received,
    required this.waived,
    required this.debtBefore,
  });

  final String receiptNumber;
  final DateTime receivedAt;
  final int received;
  final int waived;
  final int debtBefore;
  int get debtAfter => 0;

  factory LumpSettlementReceipt.fromStatus({
    required Object? status,
    required String requestId,
    required String generatorId,
    required String subscriberId,
    required LumpSettlementPlan plan,
  }) {
    if (status is! Map ||
        status['state'] != 'committed' ||
        status['requestId'] != requestId ||
        !RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
            .hasMatch(requestId) ||
        generatorId.isEmpty ||
        subscriberId.isEmpty) {
      throw const FormatException('Settlement is not confirmed');
    }
    final raw = status['receipt'];
    if (raw is! Map ||
        raw['ok'] != true ||
        raw['requestId'] != requestId ||
        raw['generatorId'] != generatorId ||
        raw['subscriberId'] != subscriberId ||
        raw['paymentId'] != 'flutter-lump-$requestId' ||
        raw['receiptNumber'] != 'REC-$requestId' ||
        raw['replayed'] != true) {
      throw const FormatException('Settlement receipt identity mismatch');
    }
    final amounts = {
      'amountIqd': plan.received,
      'waivedAmount': plan.waived,
      'debtBefore': plan.debtBefore,
      'debtAfter': 0,
    };
    for (final entry in amounts.entries) {
      if (raw[entry.key] is! int || raw[entry.key] != entry.value) {
        throw const FormatException('Settlement receipt amount mismatch');
      }
    }
    final rows = raw['allocations'];
    if (rows is! List || rows.length != plan.allocations.length) {
      throw const FormatException('Settlement allocation mismatch');
    }
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final expected = plan.allocations[i];
      if (row is! Map ||
          row['invoiceId'] != expected.invoiceId ||
          row['month'] != expected.month) {
        throw const FormatException('Settlement invoice mismatch');
      }
      final values = {
        'amount': expected.received,
        'waived': expected.waived,
        'originalTotal': expected.originalTotal,
        'paidBefore': expected.paidBefore,
      };
      for (final entry in values.entries) {
        if (row[entry.key] is! int || row[entry.key] != entry.value) {
          throw const FormatException('Settlement allocation amount mismatch');
        }
      }
    }
    final date = raw['receivedAt'];
    if (date is! String ||
        !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(date)) {
      throw const FormatException('Settlement receipt date missing');
    }
    final timestamp = DateTime.tryParse(date);
    if (timestamp == null) {
      throw const FormatException('Invalid settlement receipt date');
    }
    return LumpSettlementReceipt._(
      receiptNumber: 'REC-$requestId',
      receivedAt: timestamp,
      received: plan.received,
      waived: plan.waived,
      debtBefore: plan.debtBefore,
    );
  }
}
