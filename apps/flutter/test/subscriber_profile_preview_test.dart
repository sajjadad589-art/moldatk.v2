import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_profile_command.dart';
import 'package:moldatk_flutter/features/subscribers/presentation/subscriber_profile_preview.dart';

import 'payment_command_test.dart' as fixture;

void main() {
  Future<void> open(
    WidgetTester tester, {
    Future<void> Function(SubscriberProfileCommand)? save,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SubscriberProfilePreview(
              account: fixture.owner,
              detail: fixture.detail(),
              onSave: save,
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'Updated fixture');
    await tester.tap(find.text('معاينة التعديل'));
    await tester.pumpAndSettle();
  }

  testWidgets('default profile edit is preview only', (tester) async {
    await open(tester);
    expect(find.text('تأكيد التعديل في الاختبار'), findsNothing);
  });

  testWidgets('profile save requires explicit confirmation', (tester) async {
    var calls = 0;
    await open(
      tester,
      save: (command) async {
        calls++;
        expect(command.payload['fullName'], 'Updated fixture');
        expect(command.payload.containsKey('amountDue'), isFalse);
      },
    );
    final button = find.text('تأكيد التعديل في الاختبار');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ التعديل'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(button, findsNothing);
  });
}
