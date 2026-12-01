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

  test('new rate preserves issued invoice amounts and receipt reversals', () {
    final ledger = OfflineDemoLedger();
    ledger.collect(85, 10000);
    ledger.setNewInvoiceRate(12000);
    ledger.add('New', 3);
    expect(ledger.subscriber(85).charge, 50000);
    expect(ledger.subscriber(121).charge, 36000);
    ledger.reverse(1);
    expect(ledger.subscriber(85).remaining, 50000);
    expect(ledger.report.charges, 6036000);
  });

  test('cabin capacity prevents overload and moves preserve bills', () {
    final ledger = OfflineDemoLedger();
    ledger.saveCabin(name: 'New cabin', capacity: 5);
    ledger.move(85, 4);
    expect(ledger.cabinLoad(4), 5);
    expect(ledger.subscriber(85).charge, 50000);
    expect(() => ledger.move(86, 4), throwsFormatException);
    expect(() => ledger.add('Overload', 1, cabinId: 4), throwsFormatException);
    expect(
      () => ledger.saveCabin(id: 4, name: 'New cabin', capacity: 4),
      throwsFormatException,
    );
    expect(ledger.cabinLoad(4), 5);
  });

  test('cashbox reset preserves reports and blocks pre-reset reversal', () {
    final ledger = OfflineDemoLedger();
    ledger.collect(85, 10000);
    ledger.resetCashbox();
    expect(ledger.cashBalance, 0);
    expect(ledger.report.paid, 4210000);
    expect(ledger.withdrawn, 4210000);
    expect(() => ledger.reverse(1), throwsFormatException);
    ledger.collect(85, 20000);
    expect(ledger.cashBalance, 20000);
    ledger.reverse(2);
    expect(ledger.cashBalance, 0);
    expect(ledger.report.paid, 4210000);
    expect(() => ledger.resetCashbox(), throwsFormatException);
  });
}
