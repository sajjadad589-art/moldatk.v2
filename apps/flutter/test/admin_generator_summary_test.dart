import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/admin/domain/admin_generator_summary.dart';

void main() {
  final now = DateTime.utc(2026, 11, 30);

  test('suspension takes precedence over subscription end', () {
    expect(
      AdminGeneratorSummary.resolveStatus(
        generatorStatus: 'suspended',
        subscriptionStatus: 'active',
        endsAt: now.add(const Duration(days: 10)),
        now: now,
      ),
      AdminGeneratorStatus.suspended,
    );
  });

  test('active subscription expires at the exact end instant', () {
    expect(
      AdminGeneratorSummary.resolveStatus(
        generatorStatus: 'active',
        subscriptionStatus: 'active',
        endsAt: now,
        now: now,
      ),
      AdminGeneratorStatus.expired,
    );
    expect(
      AdminGeneratorSummary.resolveStatus(
        generatorStatus: 'active',
        subscriptionStatus: 'active',
        endsAt: now.add(const Duration(seconds: 1)),
        now: now,
      ),
      AdminGeneratorStatus.active,
    );
  });

  test('missing subscription differs from invalid end date', () {
    expect(
      AdminGeneratorSummary.resolveStatus(
        generatorStatus: 'active',
        subscriptionStatus: null,
        endsAt: null,
        now: now,
      ),
      AdminGeneratorStatus.expired,
    );
    expect(
      AdminGeneratorSummary.resolveStatus(
        generatorStatus: 'active',
        subscriptionStatus: 'active',
        endsAt: null,
        now: now,
      ),
      AdminGeneratorStatus.unknown,
    );
  });
}
