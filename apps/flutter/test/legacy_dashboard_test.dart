import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/presentation/legacy_owner_dashboard.dart';
import 'package:moldatk_flutter/features/bootstrap/presentation/dashboard_demo_screen.dart';

void main() {
  test('dashboard example uses internally consistent synthetic values', () {
    final report = DashboardDemoScreen.report();
    expect(report.paidCount, 84);
    expect(report.unpaidCount, 36);
    expect(report.charges, 6000000);
    expect(report.paid, 4200000);
    expect(report.outstanding, 1800000);
  });

  testWidgets('missing server values are not rendered as balances', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LegacyOwnerDashboard(
              report: null,
              balance: null,
              onSubscribers: null,
              onRefresh: null,
              onCashbox: null,
              onAdd: null,
              onPricing: null,
            ),
          ),
        ),
      ),
    );
    expect(find.text('لم تُقرأ الحسابات من السيرفر بعد'), findsOneWidget);
    expect(find.text('—'), findsWidgets);
    expect(find.text('0 د.ع'), findsNothing);
    expect(find.text('القاصة'), findsOneWidget);
  });
}
