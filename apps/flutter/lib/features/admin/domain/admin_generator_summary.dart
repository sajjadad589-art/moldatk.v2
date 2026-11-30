enum AdminGeneratorStatus { active, expired, suspended, unknown }

class AdminGeneratorSummary {
  const AdminGeneratorSummary({
    required this.id,
    required this.name,
    required this.owner,
    required this.area,
    required this.phone,
    required this.subscribers,
    required this.status,
    this.endsAt,
  });

  final String id;
  final String name;
  final String owner;
  final String area;
  final String phone;
  final int? subscribers;
  final AdminGeneratorStatus status;
  final DateTime? endsAt;

  static AdminGeneratorStatus resolveStatus({
    required String generatorStatus,
    required String? subscriptionStatus,
    required DateTime? endsAt,
    required DateTime now,
  }) {
    if (generatorStatus == 'suspended' || subscriptionStatus == 'suspended') {
      return AdminGeneratorStatus.suspended;
    }
    if (!const {'active', 'expired'}.contains(generatorStatus)) {
      return AdminGeneratorStatus.unknown;
    }
    if (subscriptionStatus == null || subscriptionStatus == 'expired') {
      return AdminGeneratorStatus.expired;
    }
    if (subscriptionStatus != 'active' || endsAt == null) {
      return AdminGeneratorStatus.unknown;
    }
    return endsAt.isAfter(now)
        ? AdminGeneratorStatus.active
        : AdminGeneratorStatus.expired;
  }

  bool matches(String query) {
    final term = query.trim().toLowerCase();
    return [
      name,
      owner,
      area,
      phone,
    ].any((value) => value.toLowerCase().contains(term));
  }
}
