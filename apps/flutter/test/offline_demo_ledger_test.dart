import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/bootstrap/domain/offline_demo_ledger.dart';
import 'package:moldatk_flutter/features/bootstrap/domain/offline_demo_preferences.dart';

void main() {
  test(
    'receipt template keeps visibility, custom portal and original date',
    () {
      const template = DemoReceiptTemplate(
        heading: 'مولدة السلام',
        footer: 'يرجى الاحتفاظ بالوصل',
        qrUrl: 'https://example.com/customers',
        qrCaption: 'واجهة الزبون',
        hidden: {DemoReceiptField.phone, DemoReceiptField.paid},
      );
      final issuedAt = DateTime.utc(2026, 12, 3, 12);
      final ledger = OfflineDemoLedger()..saveReceiptTemplate(template);
      ledger.activateNextMonth(ledger.nextMonth);
      ledger.collect(85, 15000);
      ledger.collect(85, 10000, issuedAt: issuedAt);
      final restored = OfflineDemoLedger.restore(ledger.journal);
      expect(restored.receipts.last.issuedAt, issuedAt);
      expect(restored.receipts.last.previousDebtBefore, 35000);
      expect(restored.receiptTemplate.heading, template.heading);
      expect(restored.receiptTemplate.footer, template.footer);
      expect(restored.receiptTemplate.qrUrl, template.qrUrl);
      expect(restored.receiptTemplate.qrCaption, template.qrCaption);
      expect(restored.receiptTemplate.shows(DemoReceiptField.phone), isFalse);
      expect(restored.receiptTemplate.shows(DemoReceiptField.paid), isFalse);
      expect(restored.receiptTemplate.shows(DemoReceiptField.qr), isTrue);
      expect(
        () => restored.saveReceiptTemplate(
          const DemoReceiptTemplate(qrUrl: 'http://example.com/customers'),
        ),
        throwsFormatException,
      );
      expect(restored.savedOperations, 4);
    },
  );

  test('free waives only the current month and lump records only cash', () {
    final ledger = OfflineDemoLedger();
    final initialCash = ledger.cashBalance;
    ledger.activateNextMonth(ledger.nextMonth);
    ledger.saveCollector(
      name: 'جابي اختبار',
      cabins: {ledger.subscriber(85).cabinId},
      permissions: {
        DemoCollectorPermission.collect,
        DemoCollectorPermission.exempt,
      },
      active: true,
    );
    final collector = ledger.collectors.single.id;
    final free = ledger.collect(
      85,
      0,
      collectorId: collector,
      method: DemoPaymentMethod.free,
    );
    expect(free.waivedAmount, 50000);
    expect(ledger.previousDebt(85), 50000);
    expect(ledger.cashBalance, initialCash);
    final partial = ledger.collect(
      85,
      12000,
      collectorId: collector,
      method: DemoPaymentMethod.partial,
    );
    expect(ledger.subscriberPaymentStatus(ledger.subscriber(85)), 'partial');
    final lump = ledger.collect(
      85,
      20000,
      collectorId: collector,
      method: DemoPaymentMethod.lump,
    );
    expect(lump.debtAfter, 0);
    expect(lump.waivedAmount, 18000);
    expect(ledger.cashBalance, initialCash + 32000);
    final replayed = OfflineDemoLedger.restore(ledger.journal);
    expect(replayed.receipts.map((receipt) => receipt.method), [
      DemoPaymentMethod.free,
      DemoPaymentMethod.partial,
      DemoPaymentMethod.lump,
    ]);
    expect(replayed.report.outstanding, ledger.report.outstanding);
    expect(replayed.canReverse(partial), isFalse);
    replayed.reverse(lump.id);
    expect(replayed.outstandingFor(replayed.subscriber(85)), 38000);
    replayed.reverse(partial.id);
    replayed.reverse(free.id);
    expect(replayed.outstandingFor(replayed.subscriber(85)), 100000);
    expect(replayed.cashBalance, initialCash);
  });

  test(
    'next month copies pricing and preserves prior invoices and allocations',
    () {
      final ledger = OfflineDemoLedger();
      final november = ledger.activeMonth;
      final december = ledger.nextMonth;
      final firstReceipt = ledger.collect(85, 15000);
      ledger.prepareMonthlyTariff(december);
      ledger.saveMonthlyTariff(december, 'normal', rate: 18000, fixedFee: 2000);
      ledger.activateMonth(december);
      final laterReceipt = ledger.collect(85, 40000);

      final restored = OfflineDemoLedger.restore(ledger.journal);
      expect(restored.billingMonths, [november, december]);
      expect(restored.isArchivedMonth(november), isTrue);
      expect(restored.tariffsFor(november)['normal'], (
        rate: 10000,
        fixedFee: 0,
      ));
      expect(restored.tariffsFor(december)['normal'], (
        rate: 18000,
        fixedFee: 2000,
      ));
      final oldInvoice = restored
          .invoicesForMonth(november)
          .singleWhere((row) => row.$1.id == 85)
          .$2;
      expect(oldInvoice.total, 50000);
      expect(oldInvoice.paid, 50000);
      expect(
        restored.receipts[firstReceipt.id - 1].allocations.single.month,
        november,
      );
      expect(laterReceipt.allocations.first.month, november);
      expect(laterReceipt.allocations.first.amount, 35000);
    },
  );

  test(
    'active tariff updates the total and protects paid and receipted invoices',
    () {
      final ledger = OfflineDemoLedger();
      final partial = ledger.collect(85, 15000);
      final reversed = ledger.collect(86, 5000);
      ledger.reverse(reversed.id);
      final month = ledger.activeMonth;
      ledger.saveMonthlyTariff(month, 'normal', rate: 16000, fixedFee: 2000);
      expect(ledger.report.charges, 6000000);
      expect(ledger.invoiceTariffs['normal']?.rate, 10000);
      final quote = ledger.previewActiveTariff(month);
      expect(quote, (count: 34, before: 6000000, after: 7088000));
      expect(
        () => ledger.applyActiveTariff(month, expectedOperations: 0),
        throwsFormatException,
      );
      ledger.applyActiveTariff(
        month,
        expectedOperations: ledger.savedOperations,
      );
      expect(ledger.report.charges, 7088000);
      expect(ledger.subscriber(1).charge, 50000);
      expect(ledger.subscriber(85).charge, 50000);
      expect(ledger.subscriber(86).charge, 50000);
      expect(ledger.subscriber(87).charge, 82000);
      expect(partial.invoiceRate, 10000);
      expect(ledger.report.paid, 4215000);
      expect(ledger.isMonthlyTariffApplied(month), isTrue);
      final operations = ledger.savedOperations;
      ledger.applyActiveTariff(month);
      expect(ledger.savedOperations, operations);
      final replayed = OfflineDemoLedger.restore(ledger.journal);
      expect(replayed.report.charges, 7088000);
      expect(replayed.invoiceTariffs['normal'], (rate: 16000, fixedFee: 2000));
    },
  );

  test('tariffs are saved per month and only the selected plan is applied', () {
    final ledger = OfflineDemoLedger();
    final receipt = ledger.collect(85, 15000);
    ledger.saveMonthlyTariff('2026-08', 'normal', rate: 12000, fixedFee: 500);
    ledger.saveMonthlyTariff('2026-12', 'normal', rate: 14000, fixedFee: 3000);
    ledger.saveMonthlyTariff('2027-03', 'normal', rate: 17000, fixedFee: 2000);
    expect(
      () => ledger.saveMonthlyTariff('2027-13', 'normal', rate: 1, fixedFee: 0),
      throwsFormatException,
    );
    expect(ledger.tariffMonths, ['2026-08', '2026-12', '2027-03']);
    expect(ledger.activeMonth, '2026-11');
    expect(ledger.subscriber(85).charge, 50000);
    expect(ledger.tariffsFor('2026-12')['normal'], (
      rate: 14000,
      fixedFee: 3000,
    ));
    expect(ledger.previewMonth('2027-03').charges, 120 * (5 * 17000 + 2000));
    expect(() => ledger.previewMonth('2027-04'), throwsFormatException);
    ledger.activateMonth('2027-03', expectedOperations: ledger.savedOperations);
    expect(ledger.activeMonth, '2027-03');
    expect(ledger.subscriber(85).charge, 87000);
    expect(ledger.invoicesFor(85).map((invoice) => invoice.month), [
      '2026-11',
      '2027-03',
    ]);
    expect(receipt.invoiceRate, 10000);
    final replayed = OfflineDemoLedger.restore(ledger.journal);
    expect(replayed.activeMonth, '2027-03');
    expect(replayed.subscriber(85).charge, 87000);
    expect(replayed.tariffMonths, ledger.tariffMonths);
  });

  test('portable backup restores financial data and settings atomically', () {
    final source = OfflineDemoLedger()
      ..collect(85, 15000)
      ..saveGenerator(
        const DemoGeneratorDetails(name: 'مولدة السلام', litersPerHour: 21.5),
      )
      ..saveReceiptTemplate(
        const DemoReceiptTemplate(heading: 'وصل محطة السلام', showCabin: false),
      );
    final backup = OfflineDemoBackup.encode(source.journal);
    String? persisted;
    var failWrite = true;
    final current = OfflineDemoLedger(
      persist: (journal) {
        if (failWrite) throw const FormatException('Disk unavailable');
        persisted = journal;
      },
    );
    expect(() => current.restoreBackup(source.journal), throwsFormatException);
    expect(() => current.restoreBackup(backup), throwsFormatException);
    expect(current.savedOperations, 0);
    expect(persisted, isNull);

    failWrite = false;
    final restored = current.restoreBackup(backup);
    expect(restored.generator.name, 'مولدة السلام');
    expect(restored.generator.litersPerHour, 21.5);
    expect(restored.receiptTemplate.heading, 'وصل محطة السلام');
    expect(restored.receiptTemplate.showCabin, isFalse);
    expect(restored.cashBalance, source.cashBalance);
    expect(restored.activity.toList(), [
      (3, 'receiptTemplate'),
      (2, 'generator'),
      (1, 'collect'),
    ]);
    expect(persisted, restored.journal);
    expect(() => current.setNewInvoiceRate(14000), throwsFormatException);
    restored.setNewInvoiceRate(14000);
    expect(OfflineDemoLedger.restore(persisted!).newInvoiceRate, 14000);
  });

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

  test('journal restores all demo operations without a server', () {
    final original = OfflineDemoLedger();
    original.setNewInvoiceRate(12500);
    original.saveCabin(name: 'Fourth', capacity: 50);
    original.add('New', 2, cabinId: 4);
    original.rename(121, 'Updated');
    original.move(85, 4);
    original.collect(121, 25000);
    original.resetCashbox();
    original.collect(85, 10000);
    original.reverse(2);
    final restored = OfflineDemoLedger.restore(original.journal);
    expect(restored.journal, original.journal);
    expect(restored.subscriber(121).name, 'Updated');
    expect(restored.subscriber(121).invoiceRate, 12500);
    expect(restored.cabinLoad(4), 7);
    expect(restored.cashBalance, 0);
    expect(restored.report.paid, 4225000);
    expect(restored.receipts.last.reversed, isTrue);
    expect(() => restored.reverse(1), throwsFormatException);
  });

  test('failed storage write does not mutate billing or receipts', () {
    final ledger = OfflineDemoLedger(
      persist: (_) => throw Exception('disk full'),
    );
    expect(() => ledger.collect(85, 10000), throwsFormatException);
    expect(ledger.subscriber(85).paid, 0);
    expect(ledger.receipts, isEmpty);
    expect(ledger.report.paid, 4200000);
    expect(() => ledger.setNewInvoiceRate(12000), throwsFormatException);
    expect(ledger.newInvoiceRate, 10000);
  });

  test('corrupt or unsupported journals are rejected', () {
    expect(() => OfflineDemoLedger.restore('not json'), throwsFormatException);
    expect(
      () => OfflineDemoLedger.restore('{"version":2,"events":[]}'),
      throwsFormatException,
    );
    expect(
      () => OfflineDemoLedger.restore(
        '{"version":1,"events":[{"op":"collect","id":85,"amount":999999}]}',
      ),
      throwsFormatException,
    );
  });

  test('receipt keeps original identity and amounts after replay', () {
    final ledger = OfflineDemoLedger();
    ledger.collect(85, 10000);
    final originalName = ledger.subscriber(85).name;
    final originalCabin = ledger.cabin(ledger.subscriber(85).cabinId).name;
    ledger.rename(85, 'Renamed');
    ledger.move(85, 2);
    ledger.setNewInvoiceRate(12000);
    ledger.collect(85, 5000);
    ledger.reverse(1);
    final restored = OfflineDemoLedger.restore(ledger.journal);
    final receipt = restored.receipts.first;
    expect(receipt.subscriberName, originalName);
    expect(receipt.cabinName, originalCabin);
    expect(restored.subscriber(85).cabinId, 2);
    expect(receipt.invoiceRate, 10000);
    expect(receipt.debtBefore, 50000);
    expect(receipt.debtAfter, 40000);
    expect(receipt.amount, 10000);
    expect(receipt.reversed, isTrue);
    expect(restored.savedOperations, 6);
  });

  test('search combines payment, cabin and Arabic digit filters', () {
    final ledger = OfflineDemoLedger();
    ledger.collect(85, 15000);
    expect(
      ledger.searchSubscribers(payment: DemoPaymentFilter.paid).length,
      84,
    );
    expect(
      ledger.searchSubscribers(payment: DemoPaymentFilter.outstanding).length,
      36,
    );
    expect(
      ledger.searchSubscribers(payment: DemoPaymentFilter.unpaid).length,
      35,
    );
    expect(
      ledger.searchSubscribers(payment: DemoPaymentFilter.partial).single.id,
      85,
    );
    expect(
      ledger
          .searchSubscribers(
            query: '٨٥',
            payment: DemoPaymentFilter.partial,
            cabinId: 1,
          )
          .single
          .id,
      85,
    );
    expect(ledger.searchSubscribers(query: '۸۵').single.id, 85);
    expect(ledger.searchSubscribers(query: '٨٥', cabinId: 2), isEmpty);
    ledger.collect(85, 35000);
    expect(
      ledger.searchSubscribers(payment: DemoPaymentFilter.partial),
      isEmpty,
    );
  });

  test('profile changes survive replay without changing finances', () {
    final ledger = OfflineDemoLedger();
    ledger.collect(85, 10000);
    ledger.editProfile(85, 'Updated', '00012345');
    expect(ledger.searchSubscribers(query: '٠٠٠١٢٣٤٥').single.id, 85);
    expect(ledger.subscriber(85).phone, '00012345');
    expect(ledger.subscriber(85).paid, 10000);
    expect(ledger.receipts.single.subscriberName, 'مشترك تجريبي 85');
    final restored = OfflineDemoLedger.restore(ledger.journal);
    expect(restored.subscriber(85).name, 'Updated');
    expect(restored.subscriber(85).phone, '00012345');
    expect(restored.report.paid, ledger.report.paid);
    restored.editProfile(85, 'Updated', '');
    expect(restored.subscriber(85).phone, isEmpty);
    restored.rename(85, 'Renamed');
    expect(restored.subscriber(85).phone, isEmpty);
  });

  test('amperage changes preserve tariff and reject payment history', () {
    final ledger = OfflineDemoLedger();
    ledger.setNewInvoiceRate(12000);
    expect(ledger.previewAmperes(85, 7), 70000);
    ledger.changeAmperes(85, 7);
    expect(ledger.subscriber(85).charge, 70000);
    expect(ledger.cabinLoad(1), 202);
    expect(ledger.report.paid, 4200000);
    expect(ledger.report.outstanding, 1820000);
    expect(() => ledger.changeAmperes(1, 7), throwsFormatException);
    ledger.collect(85, 10000);
    expect(() => ledger.changeAmperes(85, 8), throwsFormatException);
    ledger.reverse(1);
    expect(() => ledger.changeAmperes(85, 8), throwsFormatException);
    final restored = OfflineDemoLedger.restore(ledger.journal);
    expect(restored.subscriber(85).amperes, 7);
    expect(restored.subscriber(85).charge, 70000);
    expect(restored.cashBalance, 4200000);
  });

  test('discounts and exemptions remain separate from actual collection', () {
    final ledger = OfflineDemoLedger();
    ledger.setDiscount(85, 3);
    expect(ledger.subscriber(85).charge, 35000);
    expect(ledger.totalDiscount, 15000);
    expect(ledger.previewAmperes(85, 6), 45000);
    expect(() => ledger.setExemption(85, true), throwsFormatException);
    ledger.setExemption(86, true);
    expect(ledger.report.freeCount, 1);
    expect(ledger.report.paidCount, 84);
    expect(ledger.report.outstanding, 1735000);
    expect(ledger.cashBalance, 4200000);
    expect(ledger.searchSubscribers(payment: DemoPaymentFilter.free).length, 1);
    ledger.collect(85, 10000);
    expect(() => ledger.setDiscount(85, 0), throwsFormatException);
    final restored = OfflineDemoLedger.restore(ledger.journal);
    expect(restored.totalDiscount, 15000);
    expect(restored.report.freeCount, 1);
    expect(restored.cashBalance, 4210000);
    restored.setExemption(86, false);
    expect(restored.subscriber(86).charge, 50000);
    expect(restored.report.freeCount, 0);
  });

  test('tier tariffs require configuration and preserve issued invoices', () {
    final ledger = OfflineDemoLedger();
    expect(
      () => ledger.add('Shop', 3, tier: 'commercial'),
      throwsFormatException,
    );
    ledger.setTierRate('commercial', 15000);
    ledger.add('Shop', 3, tier: 'commercial');
    ledger.setTierRate('commercial', 18000);
    ledger.add('Shop 2', 3, tier: 'commercial');
    ledger.setTierRate('golden', 20000);
    ledger.add('Gold', 2, tier: 'golden');
    final restored = OfflineDemoLedger.restore(ledger.journal);
    expect(restored.subscriber(121).tier, 'commercial');
    expect(restored.subscriber(121).charge, 45000);
    expect(restored.subscriber(122).charge, 54000);
    expect(restored.subscriber(123).charge, 40000);
    expect(restored.subscriber(1).charge, 50000);
    expect(restored.newInvoiceRates['commercial'], 18000);
    expect(restored.cashBalance, 4200000);
  });

  test('next-month preview carries debt without issuing invoices', () {
    final ledger = OfflineDemoLedger();
    ledger.setNewInvoiceRate(12000);
    ledger.setDiscount(85, 3);
    ledger.setExemption(86, true);
    ledger.setTierRate('commercial', 15000);
    ledger.add('Shop', 3, tier: 'commercial');
    ledger.collect(121, 5000);
    final before = ledger.journal;
    final cash = ledger.cashBalance;
    final p = ledger.previewNextMonth();
    expect(p.month, '2026-12');
    expect(p.invoices, 121);
    expect(p.exempted, 1);
    expect(p.charges, 7167000);
    expect(p.discounts, 18000);
    expect(p.carried, 1775000);
    expect(p.outstanding, 8942000);
    expect(ledger.journal, before);
    expect(ledger.cashBalance, cash);
    expect(ledger.subscriber(1).charge, 50000);
  });

  test('next-month preview rejects fractional dinar discounts', () {
    final ledger = OfflineDemoLedger();
    ledger.setDiscount(85, 1);
    ledger.setNewInvoiceRate(10001);
    expect(ledger.previewNextMonth, throwsFormatException);
  });

  test('month activation keeps old invoices and allocates oldest first', () {
    final ledger = OfflineDemoLedger();
    ledger.setNewInvoiceRate(12000);
    final p = ledger.previewNextMonth();
    ledger.activateNextMonth(p.month);
    expect(ledger.activeMonth, '2026-12');
    expect(ledger.report.carriedDebt, 1800000);
    expect(ledger.report.charges, 7200000);
    expect(ledger.cashBalance, 4200000);
    expect(ledger.outstandingFor(ledger.subscriber(85)), 110000);
    ledger.collect(85, 70000);
    expect(ledger.receipts.single.allocations.map((a) => a.amount), [
      50000,
      20000,
    ]);
    expect(ledger.previousDebt(85), 0);
    expect(ledger.subscriber(85).paid, 20000);
    expect(ledger.report.paid, 20000);
    expect(ledger.cashBalance, 4270000);
    final restored = OfflineDemoLedger.restore(ledger.journal);
    restored.reverse(1);
    expect(restored.previousDebt(85), 50000);
    expect(restored.subscriber(85).paid, 0);
    expect(restored.cashBalance, 4200000);
    expect(restored.invoicesFor(85).first.total, 50000);
  });

  test(
    'activation rejects stale preview and preserves historical reversal',
    () {
      final ledger = OfflineDemoLedger();
      final p = ledger.previewNextMonth();
      final expected = ledger.savedOperations;
      ledger.collect(85, 10000);
      expect(
        () => ledger.activateNextMonth(p.month, expectedOperations: expected),
        throwsFormatException,
      );
      ledger.activateNextMonth(p.month);
      expect(ledger.previousDebt(85), 40000);
      ledger.reverse(1);
      expect(ledger.previousDebt(85), 50000);
      expect(ledger.cashBalance, 4200000);
      expect(() => ledger.activateNextMonth(p.month), throwsFormatException);
      expect(() => ledger.setExemption(86, true), throwsFormatException);
      expect(ledger.invoicesFor(85).length, 2);
    },
  );

  test('a custom tariff retains historical invoice and receipt prices', () {
    final ledger = OfflineDemoLedger();
    ledger.saveSubscriptionType(name: 'ليلي', rate: 17000, fixedFee: 2000);
    final tier = ledger.tierLabels.keys.last;
    ledger.add('مشترك اختبار', 5, tier: tier);
    final id = ledger.subscribers.last.id;
    expect(ledger.subscriber(id).charge, 87000);
    ledger.saveSubscriptionType(
      tier: tier,
      name: 'ليلي',
      rate: 20000,
      fixedFee: 3000,
    );
    final receipt = ledger.collect(id, 10000);
    expect(receipt.charge, 87000);
    expect(receipt.fixedFee, 2000);
    ledger.activateNextMonth('2026-12');
    final restored = OfflineDemoLedger.restore(ledger.journal);
    expect(restored.tierLabels[tier], 'ليلي');
    expect(restored.subscriber(id).charge, 103000);
    expect(restored.invoicesFor(id).first.total, 87000);
    expect(restored.receipts.single.fixedFee, 2000);
  });

  test(
    'collector mutations enforce cabin and current permissions on replay',
    () {
      final ledger = OfflineDemoLedger();
      final assigned = ledger.subscribers.firstWhere(
        (s) => s.paid == 0 && s.cabinId == 1,
      );
      final outside = ledger.subscribers.firstWhere(
        (s) => s.paid == 0 && s.cabinId != 1,
      );
      ledger.saveCollector(
        name: 'جابي الاختبار',
        cabins: {1},
        permissions: {
          DemoCollectorPermission.collect,
          DemoCollectorPermission.reports,
        },
        active: true,
      );
      final id = ledger.collectors.single.id;
      expect(
        () => ledger.collect(outside.id, 5000, collectorId: id),
        throwsFormatException,
      );
      expect(
        () => ledger.editProfile(assigned.id, 'اسم آخر', '', collectorId: id),
        throwsFormatException,
      );
      final receipt = ledger.collect(assigned.id, 5000, collectorId: id);
      expect(receipt.collectorName, 'جابي الاختبار');
      expect(
        () => ledger.reverse(receipt.id, collectorId: id),
        throwsFormatException,
      );
      expect(
        ledger.collectorReport(id).subscribers,
        ledger.subscribers.where((s) => s.cabinId == 1).length,
      );
      ledger.saveCollector(
        id: id,
        name: 'جابي الاختبار',
        cabins: {1},
        permissions: {},
        active: false,
      );
      expect(
        () => ledger.collect(assigned.id, 5000, collectorId: id),
        throwsFormatException,
      );
      final restored = OfflineDemoLedger.restore(ledger.journal);
      expect(restored.receipts.single.collectorName, 'جابي الاختبار');
      expect(restored.collectorCabins(id), isEmpty);
      expect(() => restored.collectorReport(id), throwsFormatException);
    },
  );

  test('annual invoice report does not double-count carried debt', () {
    final ledger = OfflineDemoLedger();
    ledger.activateNextMonth('2026-12');
    ledger.activateNextMonth('2027-01');
    ledger.collect(85, 70000);
    final reports = ledger.invoiceYears;
    expect(reports.length, 2);
    expect(reports.first.period, '2026');
    expect(reports.first.charges, 12000000);
    expect(reports.first.paid, 4270000);
    expect(reports.first.outstanding, 7730000);
    expect(reports.last.period, '2027');
    expect(reports.last.charges, 6000000);
    expect(reports.last.paid, 0);
    expect(ledger.invoiceMonths.length, 3);
    ledger.reverse(1);
    expect(ledger.invoiceYears.first.paid, 4200000);
    expect(ledger.invoiceYears.first.outstanding, 7800000);
    expect(ledger.cashBalance, 4200000);
  });
}
