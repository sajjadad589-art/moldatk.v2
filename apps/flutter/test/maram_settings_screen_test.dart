import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/core/config/app_config.dart';
import 'package:moldatk_flutter/features/auth/data/staging_config.dart';
import 'package:moldatk_flutter/features/auth/data/staging_session_gateway.dart';
import 'package:moldatk_flutter/features/auth/domain/operator_account.dart';
import 'package:moldatk_flutter/features/auth/domain/subscription_access.dart';
import 'package:moldatk_flutter/features/auth/presentation/staging_session_screen.dart';

import 'session_controller_test.dart' show decision, fixture;

class _MaramFixture extends StagingSessionGateway {
  _MaramFixture(super.config);
  final next = Completer<SubscriptionDecision>();
  int checks = 0;

  @override
  Future<OperatorAccount?> restore() async => fixture;

  @override
  Future<SubscriptionDecision> checkAccess(OperatorAccount account) async =>
      ++checks == 1 ? decision() : await next.future;

  @override
  Future<void> release() async {}
}

void main() {
  testWidgets('Maram owner keeps settings steady during the 15s check', (
    tester,
  ) async {
    final config = StagingConfig.validateSelfHosted(
      environment: AppEnvironment.staging,
      enabled: true,
      expectedHost: 'moldatk-stage-api.codunia.com',
      url: 'https://moldatk-stage-api.codunia.com',
      publishableKey: 'sb_publishable_fixture',
    );
    final gateway = _MaramFixture(config);
    await tester.pumpWidget(
      MaterialApp(
        home: StagingSessionScreen(config: config, gateway: gateway),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('إدارة المشتركين'), findsNothing);
    expect(find.text('تسجيل الخروج'), findsNothing);
    expect(find.text('إضافة مشترك جديد'), findsNothing);
    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    expect(find.text('إدارة المشتركين'), findsOneWidget);
    expect(find.text('تسجيل الخروج'), findsOneWidget);

    await tester.pump(const Duration(seconds: 15));
    expect(gateway.checks, 2);
    expect(find.text('إدارة المشتركين'), findsOneWidget);
    expect(find.text('جاري التحقق'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.tap(find.text('الرئيسية'));
    await tester.pump();
    expect(find.text('إدارة المشتركين'), findsNothing);
    await tester.tap(find.text('الإعدادات'));
    await tester.pump();
    expect(find.text('إدارة المشتركين'), findsOneWidget);

    gateway.next.complete(decision(active: false));
    await tester.pumpAndSettle();
    expect(find.text('إدارة المشتركين'), findsNothing);
    expect(find.text('تسجيل الخروج'), findsNothing);
    await tester.tap(find.byTooltip('الإعدادات'));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الخروج'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
