import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/presentation/generator_settings_overview.dart';
import 'package:moldatk_flutter/features/settings/domain/line_settings_command.dart';
import 'package:moldatk_flutter/features/settings/presentation/line_settings_dialog.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_draft.dart';

import 'line_settings_command_test.dart' as lines;
import 'payment_command_test.dart' as fixture;

void main() {
  testWidgets('settings actions are explicit and disabled while busy', (
    tester,
  ) async {
    final options = lines.options();
    SubscriberLineOption? selected;
    var calls = 0;
    Widget page(bool enabled) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: GeneratorSettingsOverview(
            options: options,
            enabled: enabled,
            onEditLine: (line) {
              selected = line;
              calls++;
            },
          ),
        ),
      ),
    );
    await tester.pumpWidget(page(true));
    await tester.tap(find.text('إضافة كابينة'));
    expect(calls, 1);
    expect(selected, isNull);
    await tester.tap(find.byTooltip('تعديل بيانات الكابينة'));
    expect(calls, 2);
    expect(selected?.id, 'line-a');
    await tester.pumpWidget(page(false));
    await tester.tap(find.text('إضافة كابينة'));
    await tester.tap(find.byTooltip('تعديل بيانات الكابينة'));
    expect(calls, 2);
  });

  testWidgets('edit dialog rejects capacity below load before confirmation', (
    tester,
  ) async {
    final options = lines.options();
    LineSettingsCommand? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                result = await showDialog<LineSettingsCommand>(
                  context: context,
                  builder: (_) => LineSettingsDialog(
                    account: fixture.owner,
                    options: options,
                    line: options.lines.single,
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller
          ?.text,
      'Line A',
    );
    expect(
      tester.widget<EditableText>(find.byType(EditableText).first).readOnly,
      isTrue,
    );
    final capacity = find.byType(TextFormField).last;
    await tester.ensureVisible(capacity);
    await tester.enterText(capacity, '89');
    await tester.tap(find.text('تأكيد الحفظ'));
    await tester.pumpAndSettle();
    expect(find.text('السعة غير صالحة أو أقل من الحمل الحالي'), findsOneWidget);
    expect(result, isNull);
    await tester.enterText(capacity, '120');
    await tester.tap(find.text('تأكيد الحفظ'));
    await tester.pumpAndSettle();
    expect(result?.payload['capacity'], 120);
    expect(result?.payload['lineId'], 'line-a');
  });
}
