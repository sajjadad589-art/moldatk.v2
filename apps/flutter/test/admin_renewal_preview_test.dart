import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/admin/domain/admin_renewal_preview.dart';
import 'package:moldatk_flutter/features/admin/domain/platform_admin_account.dart';

PlatformAdminAccount admin(bool allowed) =>
    PlatformAdminAccount.fromVerifiedResponses(
      authenticatedUserId: 'manager',
      account: {
        'userId': 'manager',
        'generatorId': '',
        'ownerName': 'Fixture',
        'role': 'super_admin_manager',
      },
      managerResponse: {
        'ok': true,
        'is_owner': false,
        'managers': [
          {
            'id': 'manager',
            'is_active': true,
            'is_owner': false,
            'can_activate': allowed,
            'can_edit': false,
            'can_create_generator': false,
          },
        ],
      },
    );

const monthly = AdminSubscriptionPlan(
  id: 'monthly',
  name: 'Monthly',
  price: 30000,
  active: true,
  custom: false,
  months: 1,
);

const custom = AdminSubscriptionPlan(
  id: 'test',
  name: 'Test',
  price: 0,
  active: true,
  custom: true,
);

AdminRenewalPreview preview({
  bool allowed = true,
  AdminSubscriptionPlan plan = monthly,
  int amount = 30000,
  int minutes = 0,
}) => AdminRenewalPreview.prepare(
  account: admin(allowed),
  generatorId: 'generator',
  plan: plan,
  price: amount,
  paymentMethod: 'نقدي',
  customMinutes: minutes,
);

void main() {
  test('ordinary duration matches legacy thirty-day month fallback', () {
    final result = preview();
    expect(result.duration.inDays, 30);
    expect(result.body['price_iqd'], 30000);
    expect(result.body['custom_duration_minutes'], isNull);
  });

  test('custom test duration permits explicitly free renewal', () {
    final result = preview(plan: custom, amount: 0, minutes: 30);
    expect(result.duration.inMinutes, 30);
    expect(result.body['price_iqd'], 0);
    expect(result.body['custom_duration_minutes'], 30);
  });

  test('rejects denied permissions and invalid money or duration', () {
    expect(() => preview(allowed: false), throwsFormatException);
    expect(() => preview(amount: -1), throwsFormatException);
    expect(() => preview(plan: custom), throwsFormatException);
    expect(() => preview(minutes: 30), throwsFormatException);
  });
}
