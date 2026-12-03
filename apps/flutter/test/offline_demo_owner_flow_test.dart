import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:moldatk_flutter/app/moldatk_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/presentation/legacy_owner_dashboard.dart';
import 'package:moldatk_flutter/features/bootstrap/domain/offline_demo_ledger.dart';
import 'package:moldatk_flutter/features/bootstrap/domain/offline_demo_preferences.dart';
import 'package:moldatk_flutter/features/bootstrap/presentation/offline_demo_receipt.dart';
import 'package:moldatk_flutter/features/bootstrap/presentation/offline_demo_screen.dart';
import 'package:moldatk_flutter/features/printing/data/sunmi_printer_discovery.dart';

Widget demoApp(
  Future<OfflineDemoLedger> Function() open, {
  bool showAccountChooser = false,
}) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: MoldatkTheme.build(Brightness.light),
  home: OfflineDemoScreen(
    openLedger: open,
    showAccountChooser: showAccountChooser,
  ),
);

void expectInitialDashboard(WidgetTester tester) {
  final ready = find.byKey(const ValueKey('offline-owner-ready'));
  final finder = find.byType(LegacyOwnerDashboard);
  if (ready.evaluate().isEmpty || finder.evaluate().isEmpty) {
    debugDumpApp();
  }
  expect(tester.takeException(), isNull);
  expect(ready, findsOneWidget);
  expect(finder, findsOneWidget);
  final dashboard = tester.widget<LegacyOwnerDashboard>(finder);
  expect(dashboard.report?.paidCount, 84);
  expect(dashboard.report?.unpaidCount, 36);
  expect(dashboard.balance, 4200000);
  expect(find.text('حالة تسديد المشتركين'), findsOneWidget);
  expect(find.text('نظام مولدتك'), findsOneWidget);
}

void main() {
  testWidgets('printer receives only visible receipt fields', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final pending = Completer<String>();
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, (call) {
      calls.add(call);
      return pending.future;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, null);
    });
    final receipt = OfflineDemoLedger().collect(85, 15000);
    await tester.pumpWidget(
      MaterialApp(
        home: OfflineDemoReceipt(
          receipt: receipt,
          template: const DemoReceiptTemplate(
            heading: 'مولدة السلام',
            qrUrl: 'https://example.com/customers',
            hidden: {DemoReceiptField.subscriber, DemoReceiptField.qr},
          ),
        ),
      ),
    );
    final printButton = find.text('طباعة الوصل التجريبي');
    await tester.scrollUntilVisible(printButton, 250);
    await tester.tap(printButton);
    await tester.pump();
    expect(calls.single.method, 'printDemoReceipt');
    final payload = calls.single.arguments as Map;
    expect(payload['headers'], contains('مولدة السلام'));
    expect(payload['rows'].toString(), isNot(contains(receipt.subscriberName)));
    expect(payload.containsKey('qrDataUrl'), isFalse);
    await tester.tap(printButton);
    expect(calls.length, 1);
    pending.complete('submitted');
    await tester.pumpAndSettle();
    expect(find.text('أُرسل الوصل للطابعة. تحقق من الورقة.'), findsOneWidget);
  });

  testWidgets('receipt uses selected fields and shows the configured QR', (
    tester,
  ) async {
    final receipt = OfflineDemoLedger().collect(85, 15000);
    await tester.pumpWidget(
      MaterialApp(
        home: OfflineDemoReceipt(
          receipt: receipt,
          template: const DemoReceiptTemplate(
            heading: 'مولدة السلام',
            footer: 'احتفظ بالوصل',
            qrUrl: 'https://example.com/customers',
            qrCaption: 'واجهة الزبون',
            hidden: {DemoReceiptField.subscriber, DemoReceiptField.paid},
          ),
        ),
      ),
    );
    expect(find.text('مولدة السلام'), findsOneWidget);
    expect(find.text(receipt.subscriberName), findsNothing);
    expect(find.text('المبلغ المستلم'), findsNothing);
    expect(find.text('احتفظ بالوصل'), findsOneWidget);
    expect(find.text('واجهة الزبون'), findsOneWidget);
    expect(find.text(OfflineDemoReceipt.warning), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner previews and saves a half-amp discount in one dialog', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ledger = OfflineDemoLedger();
    final discounted = ledger.previewDiscount(85, 1);
    await tester.pumpWidget(demoApp(() async => ledger));
    await tester.pumpAndSettle();

    await tester.tap(find.text('المشتركون'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '٨٥');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('offline-open-subscriber-85')));
    await tester.pumpAndSettle();
    final details = find.byKey(const ValueKey('offline-subscriber-detail-85'));
    final edit = find.text('إضافة خصم');
    await tester.scrollUntilVisible(
      edit,
      160,
      scrollable: find.descendant(
        of: details,
        matching: find.byType(Scrollable),
      ),
    );
    await Scrollable.ensureVisible(tester.element(edit), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(edit.hitTestable());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '٠٫٢');
    await tester.pumpAndSettle();
    expect(find.text('أدخل أمبيرات كاملة أو أنصاف أمبير'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '٠٫٥');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(
      find.text(
        'الفاتورة بعد الخصم: ${LegacyOwnerDashboard.money(discounted)}',
      ),
      findsOneWidget,
    );
    expect(ledger.subscriber(85).discountHalfAmperes, 0);
    await tester.tap(find.text('حفظ الخصم'));
    await tester.pumpAndSettle();
    expect(ledger.subscriber(85).discountHalfAmperes, 1);
    expect(ledger.subscriber(85).charge, discounted);
    expect(find.text('خصم الأمبيرات الشهري'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner adds a subscriber from the grouped form on a phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ledger = OfflineDemoLedger();
    ledger.saveSubscriptionType(
      tier: 'commercial',
      name: 'محلات',
      rate: 18000,
      fixedFee: 5000,
    );
    await tester.pumpWidget(demoApp(() async => ledger));
    await tester.pumpAndSettle();

    final add = find.text('إضافة مشترك');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('تفاصيل الاشتراك'), findsOneWidget);

    final save = find.text('حفظ المشترك');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('أدخل اسماً صحيحاً'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'مشترك جديد للاختبار');
    await tester.enterText(fields.last, '٥');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    final tier = find.byType(DropdownButtonFormField<String>);
    await tester.ensureVisible(tier);
    await tester.tap(tier);
    await tester.pumpAndSettle();
    await tester.tap(find.text('محلات').last);
    await tester.pumpAndSettle();
    final rate = ledger.invoiceTariffs['commercial']!.rate;
    expect(
      find.textContaining(LegacyOwnerDashboard.money(rate)),
      findsOneWidget,
    );

    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('تفاصيل الاشتراك'), findsNothing);
    final subscriber = ledger.subscribers.singleWhere(
      (subscriber) => subscriber.name == 'مشترك جديد للاختبار',
    );
    expect(subscriber.amperes, 5);
    expect(subscriber.tier, 'commercial');
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved subscription prices can update an already active month', (
    tester,
  ) async {
    final ledger = OfflineDemoLedger();
    ledger.activateNextMonth(ledger.nextMonth);
    ledger.saveSubscriptionType(
      tier: 'normal',
      name: 'نهاري',
      rate: 9000,
      fixedFee: 0,
    );
    expect(ledger.report.charges, 6000000);
    await tester.pumpWidget(demoApp(() async => ledger));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسعيرة الأمبير'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تطبيق الأسعار المحفوظة على الشهر النشط'));
    await tester.pumpAndSettle();
    expect(find.text(LegacyOwnerDashboard.money(5400000)), findsOneWidget);
    await tester.tap(find.text('اعتماد التسعيرة وتحديث الإجمالي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الرئيسية'));
    await tester.pumpAndSettle();
    expect(find.text(LegacyOwnerDashboard.money(5400000)), findsOneWidget);
    final restored = OfflineDemoLedger.restore(ledger.journal);
    expect(restored.report.charges, 5400000);
    expect(restored.tariffsFor('2026-11')['normal']!.rate, 10000);
  });

  testWidgets(
    'connection badge shows the preview sync status on small screens',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ledger = OfflineDemoLedger();
      await tester.pumpWidget(
        demoApp(() async => ledger, showAccountChooser: true),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('حالة الاتصال'), findsOneWidget);
      await tester.tap(find.text('دخول التاجر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('محلي'));
      await tester.pumpAndSettle();
      expect(find.text('آخر مزامنة ناجحة'), findsOneWidget);
      expect(
        find.text('المزامنة مع السيرفر غير مفعّلة في النسخة التجريبية.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('owner sees persistent free and lump collection notices', (
    tester,
  ) async {
    final ledger = OfflineDemoLedger();
    ledger.saveCollector(
      name: 'جابي الاختبار',
      cabins: {ledger.subscriber(85).cabinId, ledger.subscriber(86).cabinId},
      permissions: {
        DemoCollectorPermission.collect,
        DemoCollectorPermission.exempt,
      },
      active: true,
    );
    final collector = ledger.collectors.single.id;
    ledger.collect(
      85,
      0,
      collectorId: collector,
      method: DemoPaymentMethod.free,
    );
    ledger.collect(
      86,
      25000,
      collectorId: collector,
      method: DemoPaymentMethod.lump,
    );
    await tester.pumpWidget(
      demoApp(() async => OfflineDemoLedger.restore(ledger.journal)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('تنبيهات الجباية'));
    await tester.pumpAndSettle();
    expect(find.text('مجاني · مشترك تجريبي 85'), findsOneWidget);
    await tester.tap(find.text('تسديد مقطوع · مشترك تجريبي 86'));
    await tester.pumpAndSettle();
    expect(find.text('تسديد مقطوع'), findsOneWidget);
    expect(find.text('المبلغ المعفى'), findsOneWidget);
  });

  testWidgets('preview account selection scopes collector receipt history', (
    tester,
  ) async {
    final ledger = OfflineDemoLedger();
    for (final name in ['جابي التجربة الأول', 'جابي التجربة الثاني']) {
      ledger.saveCollector(
        name: name,
        cabins: {ledger.subscriber(85).cabinId, ledger.subscriber(86).cabinId},
        permissions: {
          DemoCollectorPermission.collect,
          DemoCollectorPermission.receipts,
        },
        active: true,
      );
    }
    final collectors = ledger.collectors;
    ledger.collect(85, 5000, collectorId: collectors.first.id);
    ledger.collect(86, 7000, collectorId: collectors.last.id);
    final restored = OfflineDemoLedger.restore(ledger.journal);
    await tester.pumpWidget(
      demoApp(() async => restored, showAccountChooser: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('اختيار الحساب'), findsOneWidget);
    await tester.tap(find.text('جابي التجربة الأول'));
    await tester.pumpAndSettle();
    expect(find.text('المشتركون'), findsOneWidget);
    expect(find.text('المولد'), findsNothing);
    expect(find.text('الإعدادات'), findsNothing);
    expect(find.byTooltip('إضافة مشترك جديد'), findsNothing);
    await tester.tap(find.byTooltip('سجل تسديداتي'));
    await tester.pumpAndSettle();
    expect(find.text('مشترك تجريبي 85'), findsOneWidget);
    expect(find.text('مشترك تجريبي 86'), findsNothing);
    await tester.tap(find.text('مشترك تجريبي 85'));
    await tester.pumpAndSettle();
    expect(find.text('DEMO-1'), findsOneWidget);
    await tester.tap(find.byType(BackButton).hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton).hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('خروج إلى اختيار الحساب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('دخول التاجر'));
    await tester.pumpAndSettle();
    expect(find.byType(LegacyOwnerDashboard), findsOneWidget);
  });

  testWidgets('subscriber status fills the row with readable status colors', (
    tester,
  ) async {
    final ledger = OfflineDemoLedger()
      ..collect(85, 15000)
      ..setExemption(87, true);
    await tester.pumpWidget(demoApp(() async => ledger));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المشتركون'));
    await tester.pumpAndSettle();
    for (final (id, background, label) in [
      (1, const Color(0xFF146447), 'مسدد بالكامل'),
      (85, const Color(0xFFF2B544), 'مسدد جزئياً'),
      (86, const Color(0xFF9E2942), 'غير مسدد'),
      (87, const Color(0xFF475569), 'معفى'),
    ]) {
      await tester.enterText(find.byType(TextField), 'مشترك تجريبي $id');
      await tester.pumpAndSettle();
      final row = find.byKey(ValueKey('offline-subscriber-$id'));
      final surface = tester.widget<Material>(
        find.descendant(of: row, matching: find.byType(Material)),
      );
      final status = tester.widget<Text>(
        find.descendant(of: row, matching: find.text(label)),
      );
      expect(surface.color, background);
      final luminances = [
        background.computeLuminance(),
        status.style!.color!.computeLuminance(),
      ]..sort();
      expect(
        (luminances.last + .05) / (luminances.first + .05),
        greaterThan(4.5),
      );
    }
  });

  testWidgets('tariff page opens prior invoices and their receipts', (
    tester,
  ) async {
    final ledger = OfflineDemoLedger()..collect(85, 15000);
    ledger.activateNextMonth(ledger.nextMonth);
    await tester.pumpWidget(demoApp(() async => ledger));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسعيرة الأمبير'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة تسعيرة الشهر القادم'));
    await tester.pumpAndSettle();
    expect(ledger.hasMonthlyTariff(ledger.nextMonth), isTrue);
    await tester.tap(find.text('الأشهر المحفوظة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تشرين الثاني 2026'));
    await tester.pumpAndSettle();
    final history = find.text('عرض فواتير وتسديدات الشهر').hitTestable();
    await tester.scrollUntilVisible(
      history,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(find.text('الفواتير'), findsOneWidget);
    await tester.tap(find.text('التسديدات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مشترك تجريبي 85'));
    await tester.pumpAndSettle();
    expect(find.byType(OfflineDemoReceipt), findsOneWidget);
  });

  testWidgets('dashboard total updates after accepting the active tariff', (
    tester,
  ) async {
    final ledger = OfflineDemoLedger()
      ..saveMonthlyTariff('2026-11', 'normal', rate: 16000, fixedFee: 2000);
    await tester.pumpWidget(demoApp(() async => ledger));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسعيرة الأمبير'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('معاينة اعتماد تسعيرة الشهر النشط'));
    await tester.pumpAndSettle();
    expect(find.text(LegacyOwnerDashboard.money(6000000)), findsOneWidget);
    expect(find.text(LegacyOwnerDashboard.money(7152000)), findsOneWidget);
    await tester.tap(find.text('اعتماد التسعيرة وتحديث الإجمالي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الرئيسية'));
    await tester.pumpAndSettle();
    expect(find.text(LegacyOwnerDashboard.money(7152000)), findsOneWidget);
    expect(find.text(LegacyOwnerDashboard.money(6000000)), findsNothing);
  });

  testWidgets(
    'owner can select a different month and year and save its price',
    (tester) async {
      final ledger = OfflineDemoLedger();
      await tester.pumpWidget(demoApp(() async => ledger));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسعيرة الأمبير والاشتراكات'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسعيرة الأجور الشهرية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اختيار شهر التسعيرة'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '٢٠٢٧');
      await tester.tap(find.text('كانون الأول (12)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تشرين الثاني (11)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('اختيار الشهر'));
      await tester.pumpAndSettle();
      expect(find.text('تشرين الثاني 2027'), findsOneWidget);
      await tester.tap(find.text(ledger.tierLabels['normal']!));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '١٦٠٠٠');
      await tester.enterText(find.byType(TextField).last, '٢٥٠٠');
      await tester.tap(find.text('حفظ تسعيرة الشهر'));
      await tester.pumpAndSettle();
      expect(ledger.tariffsFor('2027-11')['normal'], (
        rate: 16000,
        fixedFee: 2500,
      ));
      expect(ledger.activeMonth, '2026-11');
      expect(find.text('الأشهر المحفوظة'), findsOneWidget);
    },
  );

  testWidgets('settings folders open reports, pricing and filtered activity', (
    tester,
  ) async {
    final ledger = OfflineDemoLedger()
      ..collect(85, 15000)
      ..setNewInvoiceRate(16000);
    await tester.pumpWidget(demoApp(() async => ledger));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    expect(find.text('التقارير الشهرية'), findsNothing);
    await tester.tap(find.text('التقارير'));
    await tester.pumpAndSettle();
    expect(find.text('التقارير الشهرية'), findsOneWidget);
    expect(find.text('التقارير السنوية'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسعيرة الأمبير والاشتراكات'));
    await tester.pumpAndSettle();
    expect(find.text('أنواع الاشتراكات'), findsOneWidget);
    expect(find.text('إضافة نوع اشتراك'), findsOneWidget);

    await tester.tap(find.byTooltip('رجوع إلى الإعدادات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سجل الحركات والعمليات'));
    await tester.pumpAndSettle();
    expect(find.text('استلام تسديد'), findsOneWidget);
    expect(find.text('تعديل تسعيرة'), findsOneWidget);
    await tester.tap(find.text('كافة الحركات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('التسديدات').last);
    await tester.pumpAndSettle();
    expect(find.text('استلام تسديد'), findsOneWidget);
    expect(find.text('تعديل تسعيرة'), findsNothing);
  });

  testWidgets('owner can collect, inspect receipt and reverse offline', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 960);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ledger = OfflineDemoLedger();
    final ready = Completer<OfflineDemoLedger>();
    await tester.pumpWidget(demoApp(() => ready.future));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(LegacyOwnerDashboard), findsNothing);
    ready.complete(ledger);
    await tester.pump();
    await tester.pumpAndSettle();
    expectInitialDashboard(tester);

    await tester.tap(find.text('المشتركون'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'لا يوجد هذا الاسم');
    await tester.pumpAndSettle();
    expect(find.text('لا يوجد مشترك مطابق للبحث.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'مشترك تجريبي 85');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final subscriber = find.byKey(const ValueKey('offline-subscriber-85'));
    expect(subscriber, findsOneWidget);
    final open = find.byKey(const ValueKey('offline-open-subscriber-85'));
    expect(open, findsOneWidget);
    await tester.ensureVisible(open);
    await tester.pumpAndSettle();
    if (open.hitTestable().evaluate().isEmpty) {
      debugPrint('Subscriber row: ${tester.getRect(subscriber)}');
      debugPrint('Subscriber action: ${tester.getRect(open)}');
      debugDumpApp();
    }
    expect(open.hitTestable(), findsOneWidget);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('offline-subscriber-detail-85')),
      findsOneWidget,
    );
    final detailScroll = find.descendant(
      of: find.byKey(const ValueKey('offline-subscriber-detail-85')),
      matching: find.byType(Scrollable),
    );
    final collect = find.text('تسديد تجريبي');
    await tester.scrollUntilVisible(collect, 200, scrollable: detailScroll);
    await tester.pumpAndSettle();
    expect(collect.hitTestable(), findsOneWidget);
    final collectButton = tester.widget<FilledButton>(
      find.ancestor(
        of: collect,
        matching: find.byWidgetPredicate((widget) => widget is FilledButton),
      ),
    );
    expect(
      collectButton.style!.backgroundColor!.resolve({}),
      MoldatkTheme.collectionGreen,
    );
    await tester.tap(collect);
    await tester.pumpAndSettle();
    expect(find.text('تسديد كامل'), findsOneWidget);
    expect(find.text('مبلغ التسديد'), findsNothing);
    await tester.tap(find.text('تسديد كامل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسديد جزئي').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '15000');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد التسديد التجريبي'));
    await tester.pumpAndSettle();
    expect(ledger.subscriber(85).paid, 15000);
    expect(ledger.cashBalance, 4215000);
    expect(find.text(OfflineDemoReceipt.warning), findsOneWidget);
    expect(find.byTooltip('حالة الاتصال'), findsOneWidget);
    expect(find.text('DEMO-1'), findsOneWidget);
    await tester.tap(find.byType(BackButton).hitTestable());
    await tester.pumpAndSettle();

    final receipt = find.text('إيصال 1');
    await tester.scrollUntilVisible(receipt, 200, scrollable: detailScroll);
    await tester.pumpAndSettle();
    expect(receipt.hitTestable(), findsOneWidget);
    await tester.tap(receipt);
    await tester.pumpAndSettle();
    expect(find.text(OfflineDemoReceipt.warning), findsOneWidget);
    expect(find.text('DEMO-1'), findsOneWidget);
    await tester.tap(find.byType(BackButton).hitTestable());
    await tester.pumpAndSettle();

    final reverse = find.text('إلغاء التسديد');
    await tester.scrollUntilVisible(reverse, 200, scrollable: detailScroll);
    await tester.pumpAndSettle();
    expect(reverse.hitTestable(), findsOneWidget);
    await tester.tap(reverse);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد الإلغاء التجريبي'));
    await tester.pumpAndSettle();
    expect(ledger.subscriber(85).paid, 0);
    expect(ledger.receipts.single.reversed, isTrue);
    expect(ledger.cashBalance, 4200000);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed journal load shows error and can retry', (tester) async {
    var attempts = 0;
    final ledger = OfflineDemoLedger();
    final first = Completer<OfflineDemoLedger>();
    final second = Completer<OfflineDemoLedger>();
    await tester.pumpWidget(
      demoApp(() {
        attempts++;
        return attempts == 1 ? first.future : second.future;
      }),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    first.completeError(const FormatException('bad journal'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('تعذر فتح بيانات التجربة المحلية.'), findsOneWidget);
    expect(find.text('لم يتم حذف البيانات أو استبدالها.'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pump();
    expect(attempts, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    second.complete(ledger);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('تعذر فتح بيانات التجربة المحلية.'), findsNothing);
    expectInitialDashboard(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard opens the matching payment list', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 960);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ledger = OfflineDemoLedger();
    await tester.pumpWidget(demoApp(() async => ledger));
    await tester.pumpAndSettle();
    await tester.tap(find.text('غير المسددين').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('النتائج: 36'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '٨٥');
    await tester.pumpAndSettle();
    expect(find.text('النتائج: 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('offline-subscriber-85')), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<DemoPaymentFilter>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مسدد جزئياً').last);
    await tester.pumpAndSettle();
    expect(find.text('النتائج: 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'previous debts opens debtors and shows unpaid archived invoices',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 960);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ledger = OfflineDemoLedger();
      final previousMonth = ledger.activeMonth;
      ledger.collect(85, 12000, method: DemoPaymentMethod.partial);
      ledger.activateNextMonth(ledger.nextMonth);
      expect(ledger.subscriber(1).remaining, greaterThan(0));
      await tester.pumpWidget(demoApp(() async => ledger));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الديون السابقة').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('النتائج: 36'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'مشترك تجريبي 1');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('offline-subscriber-1')), findsNothing);
      await tester.enterText(find.byType(TextField), '٨٥');
      await tester.pumpAndSettle();
      expect(find.text('النتائج: 1'), findsOneWidget);
      expect(find.text('إجمالي الديون السابقة: 38,000 د.ع'), findsOneWidget);

      final subscriber = find.byKey(
        const ValueKey('offline-open-subscriber-85'),
      );
      await tester.ensureVisible(subscriber);
      await tester.tap(subscriber);
      await tester.pumpAndSettle();
      final debt = find.byKey(const ValueKey('offline-previous-debt-85'));
      await tester.scrollUntilVisible(
        debt,
        160,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('offline-subscriber-detail-85')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: debt, matching: find.text(previousMonth)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: debt, matching: find.text(ledger.activeMonth)),
        findsNothing,
      );
      expect(find.text('المتبقي: 38,000 د.ع'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('offline-subscriber-detail-85')),
        findsNothing,
      );
      expect(subscriber, findsOneWidget);
      expect(find.text('إجمالي الديون السابقة: 38,000 د.ع'), findsOneWidget);
      await tester.tap(find.text('الرئيسية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('المشتركون'));
      await tester.pumpAndSettle();
      expect(find.text('النتائج: 120'), findsOneWidget);
      expect(find.text('كل الحالات'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
