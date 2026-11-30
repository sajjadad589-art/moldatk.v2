import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/admin/domain/platform_admin_account.dart';

Map<String, Object?> identity(String role) => {
  'userId': 'admin',
  'generatorId': '',
  'ownerName': 'Fixture admin',
  'role': role,
};

Map<String, Object?> permissions({bool active = true}) => {
  'ok': true,
  'is_owner': false,
  'managers': [
    {
      'id': 'admin',
      'is_active': active,
      'is_owner': false,
      'can_activate': true,
      'can_edit': false,
      'can_create_generator': false,
    },
  ],
};

void main() {
  test('manager gets only explicitly verified permissions', () {
    final account = PlatformAdminAccount.fromVerifiedResponses(
      authenticatedUserId: 'admin',
      account: identity('super_admin_manager'),
      managerResponse: permissions(),
    );
    expect(account.isOwner, isFalse);
    expect(account.canActivate, isTrue);
    expect(account.canEdit, isFalse);
    expect(account.canCreateGenerator, isFalse);
  });

  test('tenant operator and inactive manager cannot become platform admin', () {
    for (final role in [
      'generator_admin',
      'collector',
      'super_admin_manager',
    ]) {
      expect(
        () => PlatformAdminAccount.fromVerifiedResponses(
          authenticatedUserId: 'admin',
          account: identity(role),
          managerResponse: permissions(active: false),
        ),
        throwsFormatException,
      );
    }
  });

  test('owner authority requires matching role and server owner flag', () {
    expect(
      () => PlatformAdminAccount.fromVerifiedResponses(
        authenticatedUserId: 'admin',
        account: identity('super_admin'),
        managerResponse: permissions(),
      ),
      throwsFormatException,
    );
    final owner = PlatformAdminAccount.fromVerifiedResponses(
      authenticatedUserId: 'admin',
      account: identity('super_admin'),
      managerResponse: {'ok': true, 'is_owner': true, 'managers': []},
    );
    expect(owner.isOwner, isTrue);
    expect(owner.canEdit, isTrue);
  });
}
