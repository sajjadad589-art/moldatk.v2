import '../../auth/domain/operator_account.dart';

/// An authoritative server observation. Never a locally estimated balance.
class CashboxSnapshot {
  const CashboxSnapshot._({
    required this.generatorId,
    required this.epoch,
    required this.balance,
    required this.resetId,
    required this.resetAt,
    required this.observedAt,
  });

  final String generatorId;
  final int epoch;
  final int balance;
  final String? resetId;
  final DateTime? resetAt;
  final DateTime observedAt;

  factory CashboxSnapshot.decode({
    required OperatorAccount account,
    required int epoch,
    required Object? response,
    required DateTime observedAt,
  }) {
    if (account.role != OperatorRole.owner ||
        epoch < 0 ||
        response is! Map ||
        !response.containsKey('reset_id') ||
        !response.containsKey('reset_at') ||
        response['balance'] is! int ||
        (response['balance'] as int) < 0) {
      throw const FormatException('Invalid cashbox response');
    }
    final id = response['reset_id'];
    final rawAt = response['reset_at'];
    DateTime? resetAt;
    if (id != null || rawAt != null) {
      if (id is! String ||
          !RegExp(
            r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
          ).hasMatch(id) ||
          rawAt is! String ||
          !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(rawAt)) {
        throw const FormatException('Invalid cashbox reset marker');
      }
      resetAt = DateTime.tryParse(rawAt);
      if (resetAt == null) {
        throw const FormatException('Invalid cashbox reset timestamp');
      }
    }
    return CashboxSnapshot._(
      generatorId: account.generatorId,
      epoch: epoch,
      balance: response['balance'] as int,
      resetId: id as String?,
      resetAt: resetAt,
      observedAt: observedAt.toUtc(),
    );
  }
}
