import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_detail.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_draft.dart';
import 'package:moldatk_flutter/features/subscribers/domain/onboarding_plan.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_service_preview.dart';

import 'payment_command_test.dart' as fixture;

SubscriberDetail detail({String notes = '', bool verified = true}) =>
    SubscriberDetail.decode(
      generatorId: 'g',
      subscriberId: 's',
      row: {
        'id': 's',
        'generator_id': 'g',
        'code': '1',
        'full_name': 'Fixture',
        'phone': '',
        'amperes': 5,
        'line_id': 'l',
        'line_name': 'A',
        'is_exempted': false,
        'tier': 'normal',
        'payment_status': 'unpaid',
        'amount_due': 40000,
        'ampere_discount': 0,
        'updated_at': '2026-11-28T00:00:00Z',
      },
      invoiceRows: [
        {
          'id': 'current',
          'generator_id': 'g',
          'subscriber_id': 's',
          'month_id': '2026-11',
          'status': 'unpaid',
          'total_amount': 40000,
          'paid_amount': 0,
          'remaining_amount': 40000,
          if (verified) 'notes': notes,
        },
      ],
      limit: 2,
      syncEpoch: 1,
      activeMonth: '2026-11',
    );

SubscriberDraftContext options({int epoch = 1, int capacity = 10}) =>
    SubscriberDraftContext(
      currentMonth: '2026-11',
      syncEpoch: epoch,
      actorId: 'owner',
      generatorId: 'g',
      hasPricing: true,
      canAdd: true,
      canApplyFree: true,
      tiers: const [
        SubscriberTierOption(id: 't', type: 'normal', name: 'Normal'),
      ],
      lines: [
        SubscriberLineOption(
          'l',
          'A',
          metadata: LineMetadata(
            zone: '',
            technician: '',
            capacity: capacity,
            load: 5,
            subscribers: 1,
            updatedAt: '2026-11-28T00:00:00Z',
          ),
        ),
      ],
      history: const [
        HistoricalTierOption(
          't',
          OnboardingTariff(
            monthId: '2026-11',
            tier: 'normal',
            pricePerAmpere: 10000,
            fixedFee: 0,
          ),
        ),
      ],
    );

SubscriberServicePreview preview(
  SubscriberDetail d,
  SubscriberDraftContext o,
) => SubscriberServicePreview.prepare(
  account: fixture.owner,
  detail: d,
  options: o,
  tierId: 't',
  amperes: 6,
  discountHalfAmperes: 1,
);

void main() {
  test('verified service preview calculates new debt from actual tier', () {
    final p = preview(detail(), options());
    expect(p.oldDebt, 40000);
    expect(p.plan.totalOutstanding, 55000);
  });

  test('protected invoice is not repriced', () {
    final p = preview(detail(notes: 'MOLDATK_LUMP_SETTLEMENT'), options());
    expect(p.plan.reprice, isFalse);
    expect(p.plan.totalOutstanding, 40000);
  });

  test(
    'rejects missing invoice notes, stale epoch and inadequate capacity',
    () {
      expect(
        () => preview(detail(verified: false), options()),
        throwsFormatException,
      );
      expect(() => preview(detail(), options(epoch: 2)), throwsFormatException);
      expect(
        () => preview(detail(), options(capacity: 5)),
        throwsFormatException,
      );
    },
  );
}
