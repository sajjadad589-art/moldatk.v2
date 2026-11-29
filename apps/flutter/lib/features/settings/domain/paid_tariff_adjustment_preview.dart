/// Accounting-only projection. Never changes invoices, cash or allocations.
/// Excess payments require an explicit credit/refund policy and approval.
class PaidTariffAdjustmentPreview {
  const PaidTariffAdjustmentPreview._({
    required this.originalCharge,
    required this.proposedCharge,
    required this.recordedPaid,
  });

  final int originalCharge;
  final int proposedCharge;
  final int recordedPaid;

  int get originalOutstanding => originalCharge - recordedPaid;
  int get chargeDifference => proposedCharge - originalCharge;
  int get proposedOutstanding =>
      proposedCharge >= recordedPaid ? proposedCharge - recordedPaid : 0;
  int get excessPaid =>
      recordedPaid > proposedCharge ? recordedPaid - proposedCharge : 0;

  /// A nonzero excess is not an authorized refund or a credit allocation.
  bool get requiresCreditPolicy => excessPaid > 0;

  factory PaidTariffAdjustmentPreview.calculate({
    required int originalCharge,
    required int recordedPaid,
    required int originalOutstanding,
    required int proposedCharge,
  }) {
    const limit = 1000000000000;
    if (originalCharge < 0 ||
        originalCharge > limit ||
        proposedCharge < 0 ||
        proposedCharge > limit ||
        recordedPaid <= 0 ||
        recordedPaid > originalCharge ||
        originalOutstanding != originalCharge - recordedPaid) {
      throw const FormatException('Unreconciled paid invoice');
    }
    return PaidTariffAdjustmentPreview._(
      originalCharge: originalCharge,
      proposedCharge: proposedCharge,
      recordedPaid: recordedPaid,
    );
  }
}
