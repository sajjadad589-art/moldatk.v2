import 'admin_renewal_preview.dart';
import 'platform_admin_account.dart';

/// Non-secret creation preview. The real authenticated endpoint must still
/// validate all fields and accept a password through a separate secure flow.
class AdminAccountPreview {
  AdminAccountPreview._(this.fields);

  final Map<String, Object?> fields;

  factory AdminAccountPreview.create({
    required PlatformAdminAccount account,
    required String name,
    required String owner,
    required String email,
    required AdminSubscriptionPlan plan,
    required DateTime startsAt,
    required int price,
    String phone = '',
    String area = '',
    int customMinutes = 0,
    Iterable<String> existingEmails = const [],
  }) {
    final address = email.trim().toLowerCase();
    if (!account.canCreateGenerator ||
        name.trim().isEmpty ||
        owner.trim().isEmpty ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address) ||
        existingEmails.any((e) => e.trim().toLowerCase() == address) ||
        !plan.active ||
        plan.id.trim().isEmpty ||
        price < 0 ||
        plan.price < 0) {
      throw const FormatException('Invalid account creation preview');
    }
    if (!plan.custom && customMinutes != 0) {
      throw const FormatException('Unexpected custom duration');
    }
    final minutes = plan.custom
        ? customMinutes
        : (plan.days ?? ((plan.months ?? 0) * 30)) * 1440;
    if (minutes <= 0 || minutes > 5256000) {
      throw const FormatException('Invalid account subscription duration');
    }
    return AdminAccountPreview._(
      Map.unmodifiable({
        'name': name.trim(),
        'owner_name': owner.trim(),
        'phone': phone.trim().isEmpty ? null : phone.trim(),
        'area': area.trim().isEmpty ? null : area.trim(),
        'email': address,
        'plan_id': plan.id,
        'starts_at': startsAt.toUtc().toIso8601String(),
        'ends_at': startsAt
            .add(Duration(minutes: minutes))
            .toUtc()
            .toIso8601String(),
        'price_iqd': price,
      }),
    );
  }

  static Map<String, Object?> statusChange({
    required PlatformAdminAccount account,
    required String generatorId,
    required bool suspended,
    String reason = '',
  }) {
    if (!account.canActivate ||
        generatorId.trim().isEmpty ||
        (suspended && reason.trim().isEmpty) ||
        reason.length > 500) {
      throw const FormatException('Invalid account status preview');
    }
    return Map.unmodifiable({
      'action': 'set_status',
      'generator_id': generatorId,
      'status': suspended ? 'suspended' : 'active',
      'reason': suspended ? reason.trim() : null,
    });
  }

  static Map<String, Object?> emailChange({
    required PlatformAdminAccount account,
    required String generatorId,
    required String email,
  }) {
    final address = email.trim().toLowerCase();
    if (!account.canEdit ||
        generatorId.trim().isEmpty ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)) {
      throw const FormatException('Invalid credential preview');
    }
    return Map.unmodifiable({
      'action': 'update_credentials',
      'generator_id': generatorId,
      'email': address,
      'password': null,
    });
  }
}
