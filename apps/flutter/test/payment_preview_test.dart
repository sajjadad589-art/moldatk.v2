import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/payments/domain/payment_command.dart';
import 'package:moldatk_flutter/features/payments/presentation/payment_preview.dart';

import 'payment_command_test.dart' as fixture;

void main() {
  Future<void> open(
    WidgetTester tester, {
    Future<void> Function(PaymentCommand)? collect,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PaymentPreview(
              account: fixture.owner,
              detail: fixture.detail(activeMonth: '2026-11'),
              onCollect: collect,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('معاينة التسديد الكامل'));
    await tester.pumpAndSettle();
  }

  testWidgets('default preview has no collection button', (tester) async {
    await open(tester);
    expect(find.text('تأكيد التسديد في الاختبار'), findsNothing);
  });

  testWidgets('explicit confirmation dispatches the preview once', (
    tester,
  ) async {
    var calls = 0;
    await open(
      tester,
      collect: (command) async {
        calls++;
        expect(command.plan.received, 70000);
      },
    );
    final button = find.text('تأكيد التسديد في الاختبار');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(button, findsNothing);
  });
}
