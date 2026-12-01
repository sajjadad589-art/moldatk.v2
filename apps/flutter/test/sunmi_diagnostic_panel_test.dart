import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/printing/data/sunmi_printer_discovery.dart';
import 'package:moldatk_flutter/features/printing/presentation/sunmi_diagnostic_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, null);
  });

  for (final response in ['submitted', 'unknown']) {
    testWidgets('paper review required after $response', (tester) async {
      var checks = 0;
      var prints = 0;
      messenger.setMockMethodCallHandler(
        SunmiPrinterDiscovery.channel,
        (call) async {
          if (call.method == 'isAvailable') {
            checks++;
            return true;
          }
          expect(call.method, 'printDiagnostic');
          prints++;
          return response;
        },
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SunmiDiagnosticPanel()),
        ),
      );
      final check = find.widgetWithText(OutlinedButton, 'فحص الاتصال');
      final print = find.widgetWithText(FilledButton, 'طباعة ورقة اختبار');
      await tester.tap(check);
      await tester.pumpAndSettle();
      await tester.tap(print);
      await tester.pumpAndSettle();
      expect(prints, 1);
      expect(tester.widget<OutlinedButton>(check).onPressed, isNull);
      expect(tester.widget<FilledButton>(print).onPressed, isNull);
      await tester.tap(find.text('راجعت الورقة فعلياً'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(print).onPressed, isNull);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(checks, 2);
      expect(prints, 1);
      expect(tester.widget<FilledButton>(print).onPressed, isNotNull);
    });
  }
}
