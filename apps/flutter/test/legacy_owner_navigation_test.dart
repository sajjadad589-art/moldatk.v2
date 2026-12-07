import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/presentation/legacy_owner_navigation.dart';

void main() {
  testWidgets('owner navigation stays at the bottom on a small phone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const contentKey = ValueKey('owner-page');
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: const SizedBox.expand(key: contentKey),
            bottomNavigationBar: LegacyOwnerNavigation(
              selected: LegacyOwnerTab.subscribers,
              onHome: () {},
              onSubscribers: () {},
              onAdd: () {},
              onSettings: () {},
              onGenerator: () {},
            ),
          ),
        ),
      ),
    );

    final nav = tester.getRect(find.byType(LegacyOwnerNavigation));
    final content = tester.getRect(find.byKey(contentKey));
    expect(nav.height, lessThan(100));
    expect(nav.bottom, 760);
    expect(content.height, greaterThan(600));
    expect(content.bottom, nav.top);
    expect(tester.takeException(), isNull);
  });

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
