import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/presentation/generator_settings_overview.dart';
import 'package:moldatk_flutter/features/subscribers/domain/onboarding_plan.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_draft.dart';

void main() {
  testWidgets('shows verified tariff price and line, not edit actions', (
    tester,
  ) async {
    final options = SubscriberDraftContext(
      currentMonth: '2026-11',
      hasPricing: true,
      canAdd: true,
      canApplyFree: true,
      tiers: const [
        SubscriberTierOption(id: 't', type: 'normal', name: 'العادي'),
      ],
      lines: const [SubscriberLineOption('l', 'الكابينة الأولى')],
      history: const [
        HistoricalTierOption(
          't',
          OnboardingTariff(
            monthId: '2026-11',
            tier: 'normal',
            pricePerAmpere: 15000,
            fixedFee: 1000,
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GeneratorSettingsOverview(options: options),
        ),
      ),
    );
    expect(find.text('العادي'), findsOneWidget);
    expect(find.textContaining('15000'), findsOneWidget);
    expect(find.text('الكابينة الأولى'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('missing tariff is explicit and lines remain visible', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GeneratorSettingsOverview(
            options: SubscriberDraftContext(
              currentMonth: '',
              hasPricing: false,
              canAdd: true,
              canApplyFree: true,
              tiers: const [],
              lines: const [SubscriberLineOption('l', 'Line')],
              history: const [],
            ),
          ),
        ),
      ),
    );
    expect(find.text('لا توجد تسعيرة نشطة معتمدة.'), findsOneWidget);
    expect(find.text('Line'), findsOneWidget);
  });
}
