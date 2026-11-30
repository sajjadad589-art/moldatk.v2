import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/presentation/legacy_owner_navigation.dart';

void main() {
  testWidgets('reports are not a standalone tab and settings opens its route', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: LegacyOwnerNavigation(
            selected: LegacyOwnerTab.home,
            onHome: () {},
            onSubscribers: () {},
            onAdd: () {},
            onSettings: () => opened++,
          ),
        ),
      ),
    );
    expect(find.text('التقارير'), findsNothing);
    expect(find.text('المزيد'), findsNothing);
    expect(find.text('الإعدادات'), findsOneWidget);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    await tester.tap(find.text('الإعدادات'));
    expect(opened, 1);
  });
}
