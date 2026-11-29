import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/app/app.dart';
import 'package:moldatk_flutter/core/config/app_config.dart';
import 'package:moldatk_flutter/features/auth/presentation/staging_session_screen.dart';
import 'package:moldatk_flutter/features/printing/presentation/sunmi_diagnostic_panel.dart';

Widget app(AppEnvironment environment) => ProviderScope(
  overrides: [
    appConfigProvider.overrideWithValue(AppConfig(environment: environment)),
  ],
  child: const MoldatkApp(),
);

void main() {
  testWidgets('development exposes diagnostics but not staging login', (
    tester,
  ) async {
    await tester.pumpWidget(app(AppEnvironment.development));
    await tester.pumpAndSettle();
    expect(find.byType(SunmiDiagnosticPanel), findsOneWidget);
    expect(find.byType(StagingSessionScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('production stays locked and exposes no printer', (
    tester,
  ) async {
    await tester.pumpWidget(app(AppEnvironment.production));
    await tester.pumpAndSettle();
    expect(
      find.text('الإطلاق الرسمي غير معتمد. الاتصال بالإنتاج معطل.'),
      findsOneWidget,
    );
    expect(find.byType(StagingSessionScreen), findsNothing);
    expect(find.byType(SunmiDiagnosticPanel), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unconfigured staging stays locked', (tester) async {
    await tester.pumpWidget(app(AppEnvironment.staging));
    await tester.pumpAndSettle();
    expect(
      find.text('إعدادات السيرفر التجريبي غير مكتملة أو غير صالحة.'),
      findsOneWidget,
    );
    expect(find.byType(StagingSessionScreen), findsNothing);
    expect(find.byType(SunmiDiagnosticPanel), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
