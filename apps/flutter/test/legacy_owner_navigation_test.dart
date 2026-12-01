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

  testWidgets('bottom navigation leaves the body visible and tappable', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var pressed = 0;
    for (final size in [const Size(430, 960), const Size(360, 640)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => pressed++,
                child: const Text('فتح المشترك'),
              ),
            ),
            bottomNavigationBar: LegacyOwnerNavigation(
              selected: LegacyOwnerTab.home,
              onHome: () {},
              onSubscribers: () {},
              onAdd: () {},
              onSettings: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(LegacyOwnerNavigation));
      expect(bar.height, lessThan(100));
      expect(bar.bottom, closeTo(size.height, 1));
      final button = find.text('فتح المشترك');
      expect(button.hitTestable(), findsOneWidget);
      expect(tester.getRect(button).bottom, lessThan(bar.top));
      await tester.tap(button);
      await tester.pump();
    }
    expect(pressed, 2);
    expect(tester.takeException(), isNull);
  });
}
