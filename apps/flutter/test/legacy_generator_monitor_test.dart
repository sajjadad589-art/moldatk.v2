import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/presentation/legacy_generator_monitor.dart';
import 'package:moldatk_flutter/features/auth/presentation/legacy_owner_navigation.dart';

void main() {
  testWidgets(
    'generator tab opens honest legacy monitor without fake readings',
    (tester) async {
      await tester.pumpWidget(MaterialApp(home: _MonitorFixture()));
      await tester.tap(find.text('المولد'));
      await tester.pumpAndSettle();
      expect(find.text('مراقبة الحالة التشغيلية'), findsOneWidget);
      expect(find.text('خزان الوقود'), findsOneWidget);
      expect(find.text('قريباً'), findsNWidgets(6));
      expect(
        find.text('سيتم ربط بيانات المولد الفعلية لاحقاً.'),
        findsOneWidget,
      );
      expect(find.byType(FilledButton), findsNothing);
    },
  );
}

class _MonitorFixture extends StatefulWidget {
  @override
  State<_MonitorFixture> createState() => _MonitorFixtureState();
}

class _MonitorFixtureState extends State<_MonitorFixture> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: _open
        ? const SingleChildScrollView(child: LegacyGeneratorMonitor())
        : const SizedBox.shrink(),
    bottomNavigationBar: LegacyOwnerNavigation(
      selected: _open ? LegacyOwnerTab.generator : LegacyOwnerTab.home,
      onHome: () => setState(() => _open = false),
      onSubscribers: null,
      onAdd: null,
      onSettings: null,
      onGenerator: () => setState(() => _open = true),
    ),
  );
}
