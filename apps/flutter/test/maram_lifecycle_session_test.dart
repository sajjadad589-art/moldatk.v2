import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/core/config/app_config.dart';
import 'package:moldatk_flutter/features/auth/data/staging_config.dart';
import 'package:moldatk_flutter/features/auth/data/staging_session_gateway.dart';
import 'package:moldatk_flutter/features/auth/domain/operator_account.dart';
import 'package:moldatk_flutter/features/auth/domain/session_controller.dart';
import 'package:moldatk_flutter/features/auth/domain/subscription_access.dart';
import 'package:moldatk_flutter/features/auth/presentation/staging_session_screen.dart';

import 'session_controller_test.dart' show decision, fixture;

final _config = StagingConfig.validateSelfHosted(
  environment: AppEnvironment.staging,
  enabled: true,
  expectedHost: 'moldatk-stage-api.codunia.com',
  url: 'https://moldatk-stage-api.codunia.com',
  publishableKey: 'sb_publishable_fixture',
);

class _Gateway extends StagingSessionGateway {
  _Gateway() : super(_config);
  bool offline = false;
  bool active = true;
  int restores = 0;
  int closes = 0;
  int activations = 0;
  int checks = 0;
  Completer<SubscriptionDecision>? pendingCheck;

  @override
  Future<OperatorAccount?> restore() async {
    restores++;
    if (offline) throw const SessionRestoreDeferred();
    return fixture;
  }

  @override
  Future<SubscriptionDecision> checkAccess(OperatorAccount account) async {
    checks++;
    return pendingCheck == null
        ? decision(active: active)
        : pendingCheck!.future;
  }

  @override
  Future<OperatorAccount> activateDevice(String code) async {
    activations++;
    return fixture;
  }

  @override
  Future<void> release() async {}

  @override
  Future<void> close() async {
    closes++;
  }
}

Future<void> _open(WidgetTester tester, _Gateway gateway) async {
  await tester.pumpWidget(
    MaterialApp(
      home: StagingSessionScreen(config: _config, gateway: gateway),
    ),
  );
  await tester.pumpAndSettle();
}

void _notifyLifecycle(WidgetTester tester, AppLifecycleState state) {
  final observer =
      tester.state(find.byType(StagingSessionScreen)) as WidgetsBindingObserver;
  observer.didChangeAppLifecycleState(state);
}

void main() {
  testWidgets(
    'Offline cold start preserves the device activation until retry',
    (tester) async {
      final gateway = _Gateway()..offline = true;
      await _open(tester, gateway);
      expect(find.text('تفعيل الجهاز'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      expect(find.text('مسح QR'), findsNothing);
      expect(find.text('صاحب المولدة'), findsNothing);
      expect(gateway.checks, 0);

      gateway.offline = false;
      await tester.tap(find.text('إعادة المحاولة'));
      await tester.pumpAndSettle();
      expect(find.text('صاحب المولدة'), findsOneWidget);
      expect(find.text('تفعيل الجهاز'), findsNothing);
      expect(gateway.restores, 2);
      expect(gateway.closes, 0);
      expect(gateway.activations, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Backgrounding during quiet verification hides account and keeps activation',
    (tester) async {
      final gateway = _Gateway();
      await _open(tester, gateway);
      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();
      expect(find.text('إدارة المشتركين'), findsOneWidget);

      final pending = Completer<SubscriptionDecision>();
      gateway.pendingCheck = pending;
      await tester.pump(const Duration(seconds: 15));
      expect(gateway.checks, 2);
      _notifyLifecycle(tester, AppLifecycleState.paused);
      await tester.pump();
      expect(find.text('إدارة المشتركين'), findsNothing);
      expect(find.text('صاحب المولدة'), findsNothing);
      expect(gateway.closes, 0);

      gateway.pendingCheck = null;
      pending.complete(decision());
      await tester.pump();
      _notifyLifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('صاحب المولدة'), findsOneWidget);
      expect(find.text('إدارة المشتركين'), findsNothing);
      expect(gateway.checks, 3);
      expect(gateway.activations, 0);
      expect(gateway.closes, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Revocation while backgrounded hides administrative controls on resume',
    (tester) async {
      final gateway = _Gateway();
      await _open(tester, gateway);
      expect(find.text('صاحب المولدة'), findsOneWidget);

      _notifyLifecycle(tester, AppLifecycleState.paused);
      await tester.pump();
      expect(find.text('صاحب المولدة'), findsNothing);
      gateway.active = false;
      _notifyLifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('الاشتراك غير فعال'), findsOneWidget);
      expect(find.text('صاحب المولدة'), findsNothing);
      expect(find.text('إدارة المشتركين'), findsNothing);
      expect(find.text('تسجيل الخروج'), findsNothing);
      expect(gateway.checks, 2);
      expect(gateway.activations, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
