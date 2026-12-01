import 'admin_generator_summary.dart';
import 'platform_admin_account.dart';

/// Synthetic administrative fixture, never connected to tenant data or auth.
class AdminDemoData {
  static final now = DateTime.utc(2026, 12, 1);
  static final generators = List<AdminGeneratorSummary>.unmodifiable([
    AdminGeneratorSummary(
      id: 'g1',
      name: 'مولدة تجريبية 1',
      owner: 'صاحب حساب افتراضي 1',
      area: 'المنطقة الأولى',
      phone: '—',
      subscribers: 420,
      status: AdminGeneratorStatus.active,
      endsAt: DateTime.utc(2026, 12, 6),
    ),
    AdminGeneratorSummary(
      id: 'g2',
      name: 'مولدة تجريبية 2',
      owner: 'صاحب حساب افتراضي 2',
      area: 'المنطقة الثانية',
      phone: '—',
      subscribers: 160,
      status: AdminGeneratorStatus.expired,
      endsAt: DateTime.utc(2026, 11, 30),
    ),
    AdminGeneratorSummary(
      id: 'g3',
      name: 'مولدة تجريبية 3',
      owner: 'صاحب حساب افتراضي 3',
      area: 'المنطقة الثالثة',
      phone: '—',
      subscribers: 85,
      status: AdminGeneratorStatus.suspended,
      endsAt: DateTime.utc(2026, 12, 15),
    ),
  ]);

  static int get totalSubscribers =>
      generators.fold(0, (sum, g) => sum + (g.subscribers ?? 0));

  static int count(AdminGeneratorStatus status) =>
      generators.where((g) => g.status == status).length;

  static int get endingSoon => generators.where((g) {
    final end = g.endsAt;
    return g.status == AdminGeneratorStatus.active &&
        end != null &&
        end.isAfter(now) &&
        !end.isAfter(now.add(const Duration(days: 7)));
  }).length;

  static PlatformAdminAccount account({
    required bool owner,
    bool canActivate = false,
    bool canEdit = false,
    bool canCreateGenerator = false,
  }) => PlatformAdminAccount.fromVerifiedResponses(
    authenticatedUserId: 'demo',
    account: {
      'userId': 'demo',
      'generatorId': '',
      'ownerName': 'إدارة تجريبية',
      'role': owner ? 'super_admin' : 'super_admin_manager',
    },
    managerResponse: {
      'ok': true,
      'is_owner': owner,
      'managers': [
        if (!owner)
          {
            'id': 'demo',
            'is_active': true,
            'is_owner': false,
            'can_activate': canActivate,
            'can_edit': canEdit,
            'can_create_generator': canCreateGenerator,
          },
      ],
    },
  );
}
