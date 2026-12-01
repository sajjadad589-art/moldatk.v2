import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/bootstrap/domain/offline_demo_ledger.dart';

void main() {
  test('demo collection updates the shared report and outstanding', () {
    final ledger = OfflineDemoLedger();
    expect(ledger.report.paid, 4200000);
    ledger.collect(85, 15000);
    expect(ledger.report.paid, 4215000);
    expect(ledger.report.outstanding, 1785000);
    expect(ledger.report.partialCount, 1);
    ledger.collect(85, 35000);
    expect(ledger.report.paidCount, 85);
    expect(ledger.report.partialCount, 0);
  });

  test('new subscriber and payment validation preserve local totals', () {
    final ledger = OfflineDemoLedger();
    ledger.add('Test subscriber', 3);
    expect(ledger.report.subscribers, 121);
    expect(ledger.report.charges, 6030000);
    expect(() => ledger.collect(121, 30001), throwsFormatException);
    expect(ledger.report.paid, 4200000);
    ledger.collect(121, 30000);
    expect(ledger.report.outstanding, 1800000);
  });
  test('demo reversal restores the exact receipt only once', () {
    final ledger = OfflineDemoLedger();
    ledger.collect(85, 15000);
    ledger.collect(85, 35000);
    ledger.reverse(1);
    expect(ledger.subscriber(85).paid, 35000);
    expect(ledger.report.paid, 4235000);
    expect(ledger.report.outstanding, 1765000);
    expect(ledger.receipts.first.reversed, isTrue);
    expect(() => ledger.reverse(1), throwsFormatException);
    ledger.reverse(2);
    expect(ledger.report.paid, 4200000);
    expect(ledger.report.outstanding, 1800000);
  });

  test('profile rename preserves billing and receipt identity', () {
    final ledger = OfflineDemoLedger();
    ledger.collect(85, 10000);
    ledger.rename(85, '  Renamed  ');
    expect(ledger.subscriber(85).name, 'Renamed');
    expect(ledger.subscriber(85).paid, 10000);
    expect(ledger.receipts.single.subscriberId, 85);
    expect(() => ledger.rename(85, ' '), throwsFormatException);
    expect(ledger.subscriber(85).name, 'Renamed');
  });
}
