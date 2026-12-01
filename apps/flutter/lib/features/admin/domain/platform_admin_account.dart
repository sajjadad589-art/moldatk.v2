enum PlatformAdminRole { owner, manager }

/// Separate administrative identity. Never grants tenant operator access.
/// Inputs must originate from the authenticated server session.
class PlatformAdminAccount {
  const PlatformAdminAccount._({
    required this.userId,
    required this.name,
    required this.role,
    required this.canActivate,
    required this.canEdit,
    required this.canCreateGenerator,
  });

  final String userId;
  final String name;
  final PlatformAdminRole role;
  final bool canActivate;
  final bool canEdit;
  final bool canCreateGenerator;

  bool get isOwner => role == PlatformAdminRole.owner;

  factory PlatformAdminAccount.fromVerifiedResponses({
    required String authenticatedUserId,
    required Object? account,
    required Object? managerResponse,
  }) {
    if (account is! Map ||
        authenticatedUserId.trim().isEmpty ||
        account['userId'] != authenticatedUserId ||
        account['generatorId'] != '' ||
        account['ownerName'] is! String ||
        (account['ownerName'] as String).trim().isEmpty ||
        managerResponse is! Map ||
        managerResponse['ok'] != true ||
        managerResponse['is_owner'] is! bool ||
        managerResponse['managers'] is! List) {
      throw const FormatException('Administrative identity unavailable');
    }
    final role = account['role'];
    if (role == 'super_admin' && managerResponse['is_owner'] == true) {
      return PlatformAdminAccount._(
        userId: authenticatedUserId,
        name: account['ownerName'] as String,
        role: PlatformAdminRole.owner,
        canActivate: true,
        canEdit: true,
        canCreateGenerator: true,
      );
    }
    if (role != 'super_admin_manager' || managerResponse['is_owner'] != false) {
      throw const FormatException('Administrative role mismatch');
    }
    final matches = (managerResponse['managers'] as List)
        .whereType<Map>()
        .where((row) => row['id'] == authenticatedUserId)
        .toList();
    if (matches.length != 1) {
      throw const FormatException('Administrative permissions unavailable');
    }
    final row = matches.single;
    if (row['is_active'] != true ||
        row['is_owner'] != false ||
        row['can_activate'] is! bool ||
        row['can_edit'] is! bool ||
        row['can_create_generator'] is! bool) {
      throw const FormatException('Administrative permissions unavailable');
    }
    return PlatformAdminAccount._(
      userId: authenticatedUserId,
      name: account['ownerName'] as String,
      role: PlatformAdminRole.manager,
      canActivate: row['can_activate'] as bool,
      canEdit: row['can_edit'] as bool,
      canCreateGenerator: row['can_create_generator'] as bool,
    );
  }
}
