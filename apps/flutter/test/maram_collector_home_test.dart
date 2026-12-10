import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/core/config/app_config.dart';
import 'package:moldatk_flutter/features/auth/data/staging_config.dart';
import 'package:moldatk_flutter/features/auth/data/staging_session_gateway.dart';
import 'package:moldatk_flutter/features/auth/domain/operator_account.dart';
import 'package:moldatk_flutter/features/auth/domain/subscription_access.dart';
import 'package:moldatk_flutter/features/auth/presentation/staging_session_screen.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber.dart';
import 'package:moldatk_flutter/features/subscribers/presentation/subscribers_screen.dart';
import 'session_controller_test.dart' show decision;

final _collector = OperatorAccount.fromJson({
  'userId': 'collector-fixture',
  'generatorId': 'generator-a',
  'generatorName': 'مولدة الاختبار',
  'role': 'collector',
});

class _CollectorGateway extends StagingSessionGateway {
  _CollectorGateway(super.config);
  int reads = 0;
  OperatorAccount? scope;

  @override
  Future<OperatorAccount?> restore() async => _collector;

  @override
  Future<SubscriptionDecision> checkAccess(OperatorAccount account) async =>
      decision();

  @override
  Future<SubscriberPage> readSubscribers(
    OperatorAccount account,
    String? afterId, {
    int pageSize = 50,
  }) async {
    reads++;
    scope = account;
    return SubscriberPage(<Subscriber>[], nextCursor: null);
  }

  @override
  Future<void> release() async {}
}

void main() {
  testWidgets('collector shortcuts open only existing authorized routes', (
    tester,
  ) async {
    final config = StagingConfig.validateSelfHosted(
      environment: AppEnvironment.staging,
      enabled: true,
      expectedHost: 'moldatk-stage-api.codunia.com',
      url: 'https://moldatk-stage-api.codunia.com',
      publishableKey: 'sb_publishable_fixture',
    );
    final gateway = _CollectorGateway(config);
    await tester.pumpWidget(
      MaterialApp(
        home: StagingSessionScreen(config: config, gateway: gateway),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('عمل الجابي'), findsOneWidget);
    expect(find.text('الصندوق المالي'), findsNothing);
    expect(find.text('إلغاء تسديد'), findsNothing);
    expect(find.text('تسجيل الخروج'), findsNothing);

    await tester.tap(find.text('عرض المشتركين'));
    await tester.pumpAndSettle();
    expect(find.byType(SubscribersScreen), findsOneWidget);
    expect(gateway.reads, 1);
    expect(gateway.scope?.role, OperatorRole.collector);
    expect(gateway.scope?.generatorId, _collector.generatorId);

    await tester.tap(find.text('الرئيسية'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعدادات الحساب'));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الخروج'), findsOneWidget);
    expect(find.text('التقارير'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
