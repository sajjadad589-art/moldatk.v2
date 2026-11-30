import 'payment_plan.dart';

/// Preview only: cash and waived debt are distinct. Never send this to the
/// ordinary collection RPC, which does not implement negotiated settlement.
class LumpSettlementAllocation {
  const LumpSettlementAllocation({
    required this.invoiceId,
    required this.month,
    required this.originalTotal,
    required this.paidBefore,
    required this.received,
    required this.waived,
  });

  final String invoiceId;
  final String month;
  final int originalTotal;
  final int paidBefore;
  final int received;
  final int waived;

  int get paidAfter => paidBefore + received;
  int get adjustedTotal => originalTotal - waived;
}

class LumpSettlementPlan {
  LumpSettlementPlan._({
    required this.debtBefore,
    required this.received,
    required this.waived,
    required List<LumpSettlementAllocation> allocations,
  }) : allocations = List.unmodifiable(allocations);

  final int debtBefore;
  final int received;
  final int waived;
  final List<LumpSettlementAllocation> allocations;
  int get debtAfter => debtBefore - received - waived;

  factory LumpSettlementPlan.calculate({
    required String activeMonth,
    required int amount,
    required int recordedOutstanding,
    required bool completeHistory,
    required bool hasActiveTariff,
    required List<PayableInvoice> invoices,
  }) {
    // Reuse the strict ledger checks and oldest-first cash allocation.
    final cash = PaymentPlan.calculate(
      activeMonth: activeMonth,
      amount: amount,
      recordedOutstanding: recordedOutstanding,
      completeHistory: completeHistory,
      hasActiveTariff: hasActiveTariff,
      invoices: invoices,
    );
    final paidByInvoice = {
      for (final allocation in cash.allocations)
        allocation.invoiceId: allocation.amount,
    };
    final payable =
        invoices
            .where(
              (invoice) =>
                  invoice.status != 'cancelled' &&
                  invoice.status != 'free' &&
                  invoice.remaining > 0,
            )
            .toList()
          ..sort((a, b) => a.month.compareTo(b.month));
    final allocations = [
      for (final invoice in payable)
        LumpSettlementAllocation(
          invoiceId: invoice.id,
          month: invoice.month,
          originalTotal: invoice.total,
          paidBefore: invoice.paid,
          received: paidByInvoice[invoice.id] ?? 0,
          waived: invoice.remaining - (paidByInvoice[invoice.id] ?? 0),
        ),
    ];
    final waived = allocations.fold<int>(0, (sum, row) => sum + row.waived);
    final received = allocations.fold<int>(0, (sum, row) => sum + row.received);
    if (received != amount ||
        received + waived != cash.debtBefore ||
        allocations.any((row) => row.adjustedTotal != row.paidAfter)) {
      throw const FormatException('Settlement does not reconcile');
    }
    return LumpSettlementPlan._(
      debtBefore: cash.debtBefore,
      received: received,
      waived: waived,
      allocations: allocations,
    );
  }
}
