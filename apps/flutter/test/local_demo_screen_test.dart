import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/bootstrap/presentation/local_demo_screen.dart';

void main() {
  testWidgets('local demo uses actual oldest-first allocation and resets', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LocalDemoScreen()));
    expect(find.text('المتبقي: 80000 د.ع'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '40000');
    await tester.tap(find.text('معاينة التسديد'));
    await tester.pumpAndSettle();
    expect(find.text('للديون السابقة: 30000 د.ع'), findsOneWidget);
    expect(find.text('للشهر الحالي: 10000 د.ع'), findsOneWidget);
    final confirm = find.text('تأكيد المحاكاة فقط');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(confirm.hitTestable(), findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.text('المتبقي: 40000 د.ع'), findsOneWidget);
    expect(find.text('المقبوض التجريبي: 40000 د.ع'), findsOneWidget);
    await tester.tap(find.byTooltip('إعادة بيانات المثال'));
    await tester.pumpAndSettle();
    expect(find.text('المتبقي: 80000 د.ع'), findsOneWidget);
  });

  testWidgets('local demo refuses overpayment', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LocalDemoScreen()));
    await tester.enterText(find.byType(TextField), '80001');
    await tester.tap(find.text('معاينة التسديد'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل مبلغاً موجباً لا يتجاوز المتبقي.'), findsOneWidget);
    expect(find.text('تأكيد المحاكاة فقط'), findsNothing);
  });
}
