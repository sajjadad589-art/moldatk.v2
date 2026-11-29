import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/settings/domain/paid_tariff_adjustment_preview.dart';

PaidTariffAdjustmentPreview preview(int charge, {int paid = 40000}) =>
    PaidTariffAdjustmentPreview.calculate(
      originalCharge: 50000,
      recordedPaid: paid,
      originalOutstanding: 50000 - paid,
      proposedCharge: charge,
    );

void main() {
  test('higher charge retains cash and increases outstanding', () {
    final value = preview(60000);
    expect(value.recordedPaid, 40000);
    expect(value.originalOutstanding, 10000);
    expect(value.proposedOutstanding, 20000);
    expect(value.chargeDifference, 10000);
    expect(value.excessPaid, 0);
  });

  test('lower charge above paid amount reduces outstanding only', () {
    final value = preview(45000);
    expect(value.recordedPaid, 40000);
    expect(value.proposedOutstanding, 5000);
    expect(value.requiresCreditPolicy, isFalse);
  });

  test('lower charge below paid amount exposes excess without losing cash', () {
    final value = preview(30000);
    expect(value.recordedPaid, 40000);
    expect(value.proposedOutstanding, 0);
    expect(value.excessPaid, 10000);
    expect(value.requiresCreditPolicy, isTrue);
  });

  test('zero or equal charge preserves all previously recorded cash', () {
    expect(preview(0).excessPaid, 40000);
    expect(preview(40000).excessPaid, 0);
    expect(preview(40000).proposedOutstanding, 0);
    expect(preview(60000, paid: 50000).proposedOutstanding, 10000);
  });

  test('rejects inconsistent ledgers and invalid monetary values', () {
    for (final charge in [-1, 1000000000001]) {
      expect(() => preview(charge), throwsFormatException);
    }
    for (final paid in [0, -1, 50001]) {
      expect(() => preview(30000, paid: paid), throwsFormatException);
    }
    expect(
      () => PaidTariffAdjustmentPreview.calculate(
        originalCharge: 50000,
        recordedPaid: 40000,
        originalOutstanding: 5000,
        proposedCharge: 30000,
      ),
      throwsFormatException,
    );
  });
}
