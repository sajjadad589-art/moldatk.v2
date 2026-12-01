import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/bootstrap/domain/offline_demo_ledger.dart';
import 'package:moldatk_flutter/features/bootstrap/presentation/offline_demo_receipt.dart';
import 'package:moldatk_flutter/features/bootstrap/presentation/offline_demo_screen.dart';

Widget demoApp(Future<OfflineDemoLedger> Function() open) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: OfflineDemoScreen(openLedger: open),
);

void main() {
  testWidgets('owner can collect, inspect receipt and reverse offline', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 960);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ledger = OfflineDemoLedger();
    await tester.pumpWidget(demoApp(() async => ledger));
    await tester.pumpAndSettle();
    expect(find.text('84'), findsOneWidget);
    expect(find.text('36'), findsOneWidget);

    await tester.tap(find.text('المشتركون'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'مشترك تجريبي 85');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('مشترك تجريبي 85'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسديد تجريبي'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '15000');
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد التسديد التجريبي'));
    await tester.pumpAndSettle();
    expect(ledger.subscriber(85).paid, 15000);
    expect(ledger.cashBalance, 4215000);

    final receipt = find.text('إيصال 1');
    await tester.ensureVisible(receipt);
    await tester.tap(receipt);
    await tester.pumpAndSettle();
    expect(find.text(OfflineDemoReceipt.warning), findsOneWidget);
    expect(find.text('DEMO-1'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final reverse = find.text('إلغاء التسديد');
    await tester.ensureVisible(reverse);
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
    await tester.pumpWidget(
      demoApp(() async {
        attempts++;
        if (attempts == 1) throw const FormatException('bad journal');
        return ledger;
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('تعذر فتح بيانات التجربة المحلية.'), findsOneWidget);
    expect(find.text('لم يتم حذف البيانات أو استبدالها.'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('تعذر فتح بيانات التجربة المحلية.'), findsNothing);
    expect(find.text('84'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
