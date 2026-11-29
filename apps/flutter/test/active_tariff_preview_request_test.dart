import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/settings/domain/active_tariff_preview_request.dart';
import 'package:moldatk_flutter/features/subscribers/domain/onboarding_plan.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_draft.dart';

import 'payment_command_test.dart' as fixture;

SubscriberDraftContext options({bool includePrice = true}) =>
    SubscriberDraftContext(
      currentMonth: '2026-11',
      syncEpoch: 2,
      actorId: fixture.owner.userId,
      generatorId: fixture.owner.generatorId,
      hasPricing: true,
      canAdd: true,
      canApplyFree: true,
      tiers: const [
        SubscriberTierOption(id: 'n', type: 'normal', name: 'Normal'),
        SubscriberTierOption(id: 'f', type: 'free', name: 'Free'),
      ],
      lines: const [],
      history: [
        if (includePrice)
          const HistoricalTierOption(
            'n',
            OnboardingTariff(
              monthId: '2026-11',
              tier: 'normal',
              pricePerAmpere: 10000,
              fixedFee: 0,
            ),
          ),
        const HistoricalTierOption(
          'f',
          OnboardingTariff(
            monthId: '2026-11',
            tier: 'free',
            pricePerAmpere: 0,
            fixedFee: 0,
          ),
        ),
      ],
    );

ActiveTariffPreviewRequest request({
  int rate = 12000,
  int free = 0,
  bool includePrice = true,
}) => ActiveTariffPreviewRequest.prepare(
  account: fixture.owner,
  options: options(includePrice: includePrice),
  prices: {
    'n': {'pricePerAmpere': rate, 'fixedFee': 0},
    'f': {'pricePerAmpere': free, 'fixedFee': 0},
  },
);

void main() {
  test('active tariff preview binds old prices and current month', () {
    final result = request();
    expect(result.payload['expectedActiveMonth'], '2026-11');
    expect(result.headers['x-moldatk-sync-epoch'], '2');
    expect((result.payload['expectedPrices'] as Map)['n'], {
      'pricePerAmpere': 10000,
      'fixedFee': 0,
    });
    expect((result.payload['prices'] as Map)['n'], {
      'pricePerAmpere': 12000,
      'fixedFee': 0,
    });
  });

  test('active tariff preview rejects unsafe and unchanged prices', () {
    expect(() => request(free: 1), throwsFormatException);
    expect(() => request(rate: 0), throwsFormatException);
    expect(() => request(rate: 10000), throwsFormatException);
    expect(() => request(includePrice: false), throwsFormatException);
  });
}
