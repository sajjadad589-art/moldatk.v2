import 'dart:math';

import '../../auth/domain/operator_account.dart';
import 'cashbox_snapshot.dart';

/// Unlike the legacy balance read, the reset observation binds a sequence.
class CashboxResetCommand {
  CashboxResetCommand._(
    this.actorId,
    this.generatorId,
    this.epoch,
    this.payload,
  );

  final String actorId;
  final String generatorId;
  final int epoch;
  final Map<String, Object?> payload;

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  factory CashboxResetCommand.prepare({
    required OperatorAccount account,
    required int epoch,
    required Object? observation,
  }) {
    if (observation is! Map ||
        observation['ok'] != true ||
        observation['generatorId'] != account.generatorId ||
        observation['epoch'] != epoch ||
        observation['lastSequence'] is! int ||
        (observation['lastSequence'] as int) <= 0) {
      throw const FormatException('Invalid reset observation');
    }
    final snapshot = CashboxSnapshot.decode(
      account: account,
      epoch: epoch,
      response: observation,
      observedAt: DateTime.now(),
    );
    if (snapshot.balance <= 0) throw StateError('Cashbox empty');
    final bytes = List.generate(16, (_) => Random.secure().nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final id =
        '${h.substring(0, 8)}-${h.substring(8, 12)}-'
        '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
    return CashboxResetCommand._(
      account.userId,
      account.generatorId,
      epoch,
      Map.unmodifiable({
        'requestId': id,
        'expectedBalance': snapshot.balance,
        'expectedResetId': snapshot.resetId,
        'expectedLastSequence': observation['lastSequence'],
      }),
    );
  }

  factory CashboxResetCommand.restore(
    Object? value, {
    required OperatorAccount account,
  }) {
    if (value is! Map ||
        value['v'] != 1 ||
        account.role != OperatorRole.owner ||
        value['actorId'] != account.userId ||
        value['generatorId'] != account.generatorId ||
        value['epoch'] is! int ||
        (value['epoch'] as int) < 0 ||
        value['payload'] is! Map) {
      throw const FormatException('Invalid stored cashbox reset');
    }
    final p = value['payload'] as Map;
    final id = p['requestId'];
    final marker = p['expectedResetId'];
    if (p.length != 4 ||
        !p.containsKey('expectedResetId') ||
        id is! String ||
        !_uuid.hasMatch(id) ||
        p['expectedBalance'] is! int ||
        (p['expectedBalance'] as int) <= 0 ||
        p['expectedLastSequence'] is! int ||
        (p['expectedLastSequence'] as int) <= 0 ||
        (marker != null &&
            (marker is! String ||
                !RegExp(
                  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
                ).hasMatch(marker)))) {
      throw const FormatException('Invalid reset payload');
    }
    return CashboxResetCommand._(
      account.userId,
      account.generatorId,
      value['epoch'] as int,
      Map.unmodifiable(Map<String, Object?>.from(p)),
    );
  }

  void assertAccount(OperatorAccount account) {
    if (account.role != OperatorRole.owner ||
        actorId != account.userId ||
        generatorId != account.generatorId) {
      throw StateError('Reset account mismatch');
    }
  }

  Map<String, Object?> toRecoveryJson() => Map.unmodifiable({
    'v': 1,
    'actorId': actorId,
    'generatorId': generatorId,
    'epoch': epoch,
    'payload': payload,
  });

  Map<String, String> get headers =>
      Map.unmodifiable({'x-moldatk-sync-epoch': epoch.toString()});

  Map<String, Object?> get arguments =>
      Map.unmodifiable({'p_command': payload, 'p_expected_epoch': epoch});

  /// A zero here means the original reset event, not the current cashbox.
  CashboxSnapshot verifyReceipt(OperatorAccount account, Object? response) {
    assertAccount(account);
    if (response is! Map ||
        response['ok'] != true ||
        response['generatorId'] != generatorId ||
        response['epoch'] != epoch ||
        response['requestId'] != payload['requestId'] ||
        response['reset_id'] != payload['requestId'] ||
        response['previousBalance'] != payload['expectedBalance'] ||
        response['baselineSequence'] != payload['expectedLastSequence'] ||
        response['balance'] != 0 ||
        response['replayed'] is! bool) {
      throw const FormatException('Invalid cashbox reset receipt');
    }
    return CashboxSnapshot.decode(
      account: account,
      epoch: epoch,
      response: response,
      observedAt: DateTime.now(),
    );
  }
}
