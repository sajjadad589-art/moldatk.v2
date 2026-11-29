import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/presentation/operations_dashboard.dart';

void main() {
  testWidgets('dashboard dispatches enabled actions only', (tester) async {
    var called = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OperationsDashboard(
            sections: [
              OperationSection(
                title: 'Operations',
                actions: [
                  OperationAction(
                    label: 'Enabled',
                    description: 'Fixture',
                    icon: Icons.people,
                    onPressed: () => called++,
                  ),
                  const OperationAction(
                    label: 'Disabled',
                    description: 'Fixture',
                    icon: Icons.lock,
                    onPressed: null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Enabled'));
    await tester.tap(find.text('Disabled'));
    expect(called, 1);
  });
}
