import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:moldatk_flutter/app/moldatk_theme.dart';
import 'package:moldatk_flutter/features/bootstrap/domain/offline_demo_ledger.dart';
import 'package:moldatk_flutter/features/bootstrap/presentation/offline_demo_screen.dart';
import 'package:moldatk_flutter/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Arabic startup and isolated partial collection on iOS', (
    tester,
  ) async {
    app.main();
    await tester.pumpAndSettle();
    expect(find.text('تأسيس التطبيق'), findsOneWidget);
    expect(
      find.text('نسخة هندسية داخلية. لا تتصل ببيانات المشتركين.'),
      findsOneWidget,
    );
    final demo = find.text('تجربة التحصيل ببيانات وهمية');
    await tester.ensureVisible(demo);
    await tester.tap(demo);
    await tester.pumpAndSettle();
    expect(find.text('المتبقي: 80000 د.ع'), findsOneWidget);

    final amount = find.byType(TextField);
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(amount, 150, scrollable: list);
    await tester.enterText(amount, '40000');
    // Dismiss the iOS keyboard before scrolling the payment viewport.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final preview = find.text('معاينة التسديد');
    await tester.scrollUntilVisible(preview, 150, scrollable: list);
    await tester.tap(preview);
    await tester.pumpAndSettle();
    final confirm = find.text('تأكيد المحاكاة فقط');
    await tester.scrollUntilVisible(confirm, 150, scrollable: list);
    await tester.pumpAndSettle();
    expect(confirm.hitTestable(), findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    final remaining = find.text('المتبقي: 40000 د.ع');
    await tester.scrollUntilVisible(remaining, -150, scrollable: list);
    expect(remaining, findsOneWidget);
    expect(find.text('المقبوض التجريبي: 40000 د.ع'), findsOneWidget);
    await tester.tap(find.byTooltip('إعادة بيانات المثال'));
    await tester.pumpAndSettle();
    expect(find.text('المتبقي: 80000 د.ع'), findsOneWidget);
    // Material AppBar uses BackButton on iOS too, not a Cupertino bar.
    final back = find.byType(BackButton).hitTestable();
    expect(back, findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('تأسيس التطبيق'), findsOneWidget);
    final dashboard = find.text('معاينة الواجهة الرئيسية');
    await tester.ensureVisible(dashboard);
    await tester.tap(dashboard);
    await tester.pumpAndSettle();
    expect(find.text('مولدة تجريبية — بيانات اصطناعية فقط'), findsOneWidget);
    expect(find.text('84'), findsOneWidget);
    expect(find.text('36'), findsOneWidget);
    expect(find.text('القاصة'), findsOneWidget);
  });

  testWidgets('monthly and annual reports are accessed from iOS settings', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: MoldatkTheme.build(Brightness.light),
        home: OfflineDemoScreen(openLedger: () async => OfflineDemoLedger()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('التقارير الشهرية'), findsNothing);
    expect(find.text('التقارير السنوية'), findsNothing);

    await tester.tap(find.text('الإعدادات').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('التقارير').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('التقارير الشهرية').hitTestable(), findsOneWidget);
    final annual = find.text('التقارير السنوية').hitTestable();
    await tester.scrollUntilVisible(
      annual,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(annual, findsOneWidget);
    await tester.tap(annual);
    await tester.pumpAndSettle();
    final invoiceTotal = find.text('إجمالي الاستحقاق').hitTestable();
    await tester.scrollUntilVisible(
      invoiceTotal,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(invoiceTotal, findsOneWidget);
  });
}
