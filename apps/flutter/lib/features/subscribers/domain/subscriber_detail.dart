import 'subscriber.dart';

class SubscriberInvoiceSummary {
  const SubscriberInvoiceSummary._({
    required this.id,
    required this.month,
    required this.status,
    required this.total,
    required this.paid,
    required this.remaining,
    required this.notes,
    required this.notesVerified,
  });

  final String id;
  final String month;
  final String status;
  final int total;
  final int paid;
  final int remaining;
  final String notes;
  final bool notesVerified;

  factory SubscriberInvoiceSummary.fromRow(
    Map<String, dynamic> row, {
    required String generatorId,
    required String subscriberId,
  }) {
    if (row['generator_id'] != generatorId ||
        row['subscriber_id'] != subscriberId) {
      throw const FormatException('Invoice scope mismatch');
    }
    final id = row['id'];
    final month = row['month_id'];
    final status = row['status'];
    if (id is! String ||
        id.trim().isEmpty ||
        month is! String ||
        !RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(month) ||
        status is! String ||
        !const {
          'paid',
          'partial',
          'unpaid',
          'cancelled',
          'free',
        }.contains(status)) {
      throw const FormatException('Invalid invoice summary');
    }
    final notes = row['notes'];
    if (notes != null && notes is! String) {
      throw const FormatException('Invalid invoice notes');
    }
    return SubscriberInvoiceSummary._(
      id: id,
      month: month,
      status: status,
      total: _money(row['total_amount']),
      paid: _money(row['paid_amount']),
      remaining: _money(row['remaining_amount']),
      notes: notes as String? ?? '',
      notesVerified: row.containsKey('notes'),
    );
  }
}

class SubscriberDetail {
  SubscriberDetail._({
    required this.subscriber,
    required this.tier,
    required this.paymentStatus,
    required this.amountDue,
    required List<SubscriberInvoiceSummary> invoices,
    required this.hasMore,
    required this.updatedAt,
    required this.syncEpoch,
    required this.activeMonth,
    required this.discountHalfAmperes,
  }) : invoices = List.unmodifiable(invoices);

  final Subscriber subscriber;
  final String tier;
  final String paymentStatus;
  final int amountDue;
  final List<SubscriberInvoiceSummary> invoices;
  final bool hasMore;
  final String? updatedAt;
  final int? syncEpoch;
  final String? activeMonth;
  final int? discountHalfAmperes;

  factory SubscriberDetail.decode({
    required String generatorId,
    required String subscriberId,
    required Map<String, dynamic> row,
    required List<Map<String, dynamic>> invoiceRows,
    required int limit,
    int? syncEpoch,
    String? activeMonth,
  }) {
    if (limit < 1 || limit > 100 || invoiceRows.length > limit + 1) {
      throw const FormatException('Invalid detail page');
    }
    final subscriber = Subscriber.fromRow(
      row,
      expectedGeneratorId: generatorId,
    );
    if (subscriber.id != subscriberId) {
      throw const FormatException('Subscriber identity mismatch');
    }
    final version = row['updated_at'];
    if (version != null &&
        (version is! String ||
            DateTime.tryParse(version) == null ||
            !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(version))) {
      throw const FormatException('Invalid subscriber version');
    }
    if (syncEpoch != null && syncEpoch < 0) {
      throw const FormatException('Invalid reset epoch');
    }
    if (activeMonth != null &&
        !RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(activeMonth)) {
      throw const FormatException('Invalid active month');
    }
    final tier = row['tier'];
    final status = row['payment_status'];
    if (tier is! String ||
        !const {
          'normal',
          'commercial',
          'golden',
          'free',
          'custom',
        }.contains(tier) ||
        status is! String ||
        !const {'paid', 'partial', 'unpaid', 'free'}.contains(status)) {
      throw const FormatException('Invalid subscriber detail');
    }
    final seen = <String>{};
    final invoices = <SubscriberInvoiceSummary>[];
    for (final row in invoiceRows) {
      final invoice = SubscriberInvoiceSummary.fromRow(
        row,
        generatorId: generatorId,
        subscriberId: subscriberId,
      );
      if (!seen.add(invoice.id)) {
        throw const FormatException('Duplicate invoice');
      }
      invoices.add(invoice);
    }
    final discount = row['ampere_discount'];
    int? halfDiscount;
    if (discount != null) {
      if (discount is! num ||
          !discount.isFinite ||
          discount < 0 ||
          discount > subscriber.amperes ||
          (discount * 2) % 1 != 0) {
        throw const FormatException('Invalid ampere discount');
      }
      halfDiscount = (discount * 2).toInt();
    }
    return SubscriberDetail._(
      subscriber: subscriber,
      tier: tier,
      paymentStatus: status,
      amountDue: _money(row['amount_due']),
      invoices: invoices.take(limit).toList(),
      hasMore: invoices.length > limit,
      updatedAt: version as String?,
      syncEpoch: syncEpoch,
      activeMonth: activeMonth,
      discountHalfAmperes: halfDiscount,
    );
  }
}

int _money(Object? value) {
  if (value is! int || value < 0) {
    throw const FormatException('Invalid integer IQD amount');
  }
  return value;
}
