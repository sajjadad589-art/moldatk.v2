import '../../auth/domain/operator_account.dart';
import 'service_edit_plan.dart';
import 'subscriber_detail.dart';
import 'subscriber_draft.dart';

/// Scoped preview; never authorizes a write or a cash collection.
class SubscriberServicePreview {
  const SubscriberServicePreview._({
    required this.amperes,
    required this.discountHalfAmperes,
    required this.tier,
    required this.plan,
    required this.oldDebt,
  });

  final int amperes;
  final int discountHalfAmperes;
  final SubscriberTierOption tier;
  final ServiceEditPlan plan;
  final int oldDebt;

  factory SubscriberServicePreview.prepare({
    required OperatorAccount account,
    required SubscriberDetail detail,
    required SubscriberDraftContext options,
    required String tierId,
    required int amperes,
    required int discountHalfAmperes,
  }) {
    final sub = detail.subscriber;
    if (account.role != OperatorRole.owner ||
        account.generatorId != sub.generatorId ||
        options.actorId != account.userId ||
        options.generatorId != account.generatorId ||
        options.syncEpoch == null ||
        options.syncEpoch != detail.syncEpoch ||
        detail.updatedAt == null ||
        detail.discountHalfAmperes == null ||
        detail.hasMore ||
        !options.hasPricing ||
        options.currentMonth != detail.activeMonth ||
        detail.invoices.any((row) => !row.notesVerified) ||
        amperes <= 0 ||
        amperes > 999999) {
      throw const FormatException('Incomplete service preview');
    }
    final tier = options.tiers.singleWhere((t) => t.id == tierId);
    final rate = options.history
        .singleWhere(
          (h) =>
              h.tierId == tierId &&
              h.tariff.monthId == options.currentMonth &&
              h.tariff.tier == tier.type,
        )
        .tariff;
    final line = options.lines.singleWhere((l) => l.id == sub.lineId);
    final metadata = line.metadata;
    if (metadata == null) {
      throw const FormatException('Missing line capacity');
    }
    if (metadata.load < sub.amperes ||
        (metadata.capacity > 0 &&
            metadata.load - sub.amperes + amperes > metadata.capacity)) {
      throw const FormatException('Line capacity or load mismatch');
    }
    final outstanding = detail.invoices
        .where((row) => row.status != 'cancelled')
        .fold<int>(0, (sum, row) => sum + row.remaining);
    if (outstanding != detail.amountDue) {
      throw const FormatException('Debt needs reconciliation');
    }
    final plan = ServiceEditPlan.calculate(
      currentMonth: options.currentMonth,
      existingTier: detail.tier,
      newTier: tier.type,
      amperes: amperes,
      discountHalfAmperes: discountHalfAmperes,
      pricePerAmpere: rate.pricePerAmpere,
      fixedFee: rate.fixedFee,
      completeHistory: true,
      invoices: [
        for (final row in detail.invoices)
          ServiceEditInvoice(
            id: row.id,
            month: row.month,
            status: row.status,
            total: row.total,
            paid: row.paid,
            remaining: row.remaining,
            notes: row.notes,
          ),
      ],
    );
    return SubscriberServicePreview._(
      amperes: amperes,
      discountHalfAmperes: discountHalfAmperes,
      tier: tier,
      plan: plan,
      oldDebt: outstanding,
    );
  }
}
