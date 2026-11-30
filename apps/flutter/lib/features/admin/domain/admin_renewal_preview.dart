import 'platform_admin_account.dart';

class AdminSubscriptionPlan {
  const AdminSubscriptionPlan({
    required this.id,
    required this.name,
    required this.price,
    required this.active,
    required this.custom,
    this.days,
    this.months,
  });

  final String id;
  final String name;
  final int price;
  final bool active;
  final bool custom;
  final int? days;
  final int? months;
}

/// Local preview of the existing renewal endpoint contract. This class does
/// not grant authority, dispatch a request, or claim a new expiry date.
class AdminRenewalPreview {
  AdminRenewalPreview._(this.duration, this.body);

  final Duration duration;
  final Map<String, Object?> body;

  factory AdminRenewalPreview.prepare({
    required PlatformAdminAccount account,
    required String generatorId,
    required AdminSubscriptionPlan plan,
    required int price,
    required String paymentMethod,
    String notes = '',
    int customMinutes = 0,
  }) {
    if (!account.canActivate ||
        generatorId.trim().isEmpty ||
        plan.id.trim().isEmpty ||
        !plan.active ||
        plan.price < 0 ||
        price < 0 ||
        paymentMethod.trim().isEmpty ||
        paymentMethod.length > 100 ||
        notes.length > 500) {
      throw const FormatException('Invalid renewal scope or amount');
    }
    final int minutes;
    if (plan.custom) {
      minutes = customMinutes;
    } else {
      if (customMinutes != 0) {
        throw const FormatException('Unexpected custom duration');
      }
      final days = plan.days ?? ((plan.months ?? 0) * 30);
      minutes = days * 1440;
    }
    if (minutes <= 0 || minutes > 5256000) {
      throw const FormatException('Invalid subscription duration');
    }
    return AdminRenewalPreview._(
      Duration(minutes: minutes),
      Map.unmodifiable({
        'generator_id': generatorId,
        'plan_id': plan.id,
        'price_iqd': price,
        'payment_method': paymentMethod.trim(),
        'notes': notes.trim().isEmpty ? null : notes.trim(),
        'custom_duration_minutes': plan.custom ? customMinutes : null,
      }),
    );
  }
}
