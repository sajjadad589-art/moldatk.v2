import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/admin/domain/admin_account_preview.dart';
import 'package:moldatk_flutter/features/admin/domain/admin_renewal_preview.dart';
import 'package:moldatk_flutter/features/admin/domain/platform_admin_account.dart';

PlatformAdminAccount manager(bool allowed) =>
    PlatformAdminAccount.fromVerifiedResponses(
      authenticatedUserId: 'm',
      account: {
        'userId': 'm',
        'generatorId': '',
        'ownerName': 'Fixture',
        'role': 'super_admin_manager',
      },
      managerResponse: {
        'ok': true,
        'is_owner': false,
        'managers': [
          {
            'id': 'm',
            'is_active': true,
            'is_owner': false,
            'can_activate': allowed,
            'can_edit': allowed,
            'can_create_generator': allowed,
          },
        ],
      },
    );

AdminAccountPreview create({bool allowed = true, List<String> emails = const []}) =>
    AdminAccountPreview.create(
      account: manager(allowed),
      name: 'Test',
      owner: 'Owner',
      email: 'DEMO@example.invalid',
      plan: const AdminSubscriptionPlan(
        id: 'monthly',
        name: 'Monthly',
        price: 30000,
        active: true,
        custom: false,
        days: 30,
      ),
      startsAt: DateTime.utc(2026, 11, 1),
      price: 30000,
      existingEmails: emails,
    );

void main() {
  test('creation preview normalizes email and never retains a password', () {
    final result = create();
    expect(result.fields['email'], 'demo@example.invalid');
    expect(result.fields.containsKey('password'), isFalse);
    expect(result.fields['ends_at'], '2026-12-01T00:00:00.000Z');
  });

  test('creation rejects duplicate email and missing permission', () {
    expect(() => create(allowed: false), throwsFormatException);
    expect(
      () => create(emails: [' demo@example.invalid ']),
      throwsFormatException,
    );
  });

  test('suspension needs permission and reason', () {
    expect(
      () => AdminAccountPreview.statusChange(
        account: manager(true),
        generatorId: 'g',
        suspended: true,
      ),
      throwsFormatException,
    );
    expect(
      () => AdminAccountPreview.statusChange(
        account: manager(false),
        generatorId: 'g',
        suspended: false,
      ),
      throwsFormatException,
    );
    expect(
      AdminAccountPreview.statusChange(
        account: manager(true),
        generatorId: 'g',
        suspended: false,
      )['status'],
      'active',
    );
  });

  test('email changes require edit permission', () {
    expect(
      () => AdminAccountPreview.emailChange(
        account: manager(false),
        generatorId: 'g',
        email: 'demo@example.invalid',
      ),
      throwsFormatException,
    );
  });
}
