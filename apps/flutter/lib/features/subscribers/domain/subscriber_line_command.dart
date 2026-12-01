import 'dart:math';

import '../../auth/domain/operator_account.dart';
import 'subscriber_detail.dart';
import 'subscriber_draft.dart';

/// Immutable owner-only move; never includes financial fields.
class SubscriberLineCommand {
  SubscriberLineCommand._(
    this.actorId,
    this.generatorId,
    this.epoch,
    this.payload,
  );

  final String actorId;
  final String generatorId;
  final int epoch;
  final Map<String, Object?> payload;

  factory SubscriberLineCommand.prepare({
    required OperatorAccount account,
    required SubscriberDetail detail,
    required SubscriberDraftContext options,
    required String lineId,
  }) {
    final sub = detail.subscriber;
    final epoch = detail.syncEpoch;
    final version = detail.updatedAt;
    if (account.role != OperatorRole.owner ||
        sub.generatorId != account.generatorId ||
        options.generatorId != account.generatorId ||
        options.actorId != account.userId ||
        epoch == null ||
        epoch < 0 ||
        options.syncEpoch != epoch ||
        version == null ||
        lineId.isEmpty ||
        lineId == sub.lineId ||
        options.lines.where((line) => line.id == lineId).length != 1) {
      throw const FormatException('Invalid subscriber line move');
    }
    final target = options.lines.singleWhere((line) => line.id == lineId);
    final metadata = target.metadata;
    // The server repeats this check against locked, live cabinet counters.
    if (metadata != null &&
        metadata.capacity > 0 &&
        metadata.load + sub.amperes > metadata.capacity) {
      throw const FormatException('Target line capacity exceeded');
    }
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final id =
        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
    return SubscriberLineCommand._(
      account.userId,
      account.generatorId,
      epoch,
      Map.unmodifiable({
        'requestId': id,
        'subscriberId': sub.id,
        'lineId': lineId,
        'expectedUpdatedAt': version,
      }),
    );
  }

  Map<String, String> get headers =>
      Map.unmodifiable({'x-moldatk-sync-epoch': epoch.toString()});

  Map<String, Object?> get arguments =>
      Map.unmodifiable({'p_command': payload, 'p_expected_epoch': epoch});

  void assertAccount(OperatorAccount account) {
    if (account.role != OperatorRole.owner ||
        actorId != account.userId ||
        generatorId != account.generatorId) {
      throw StateError('Line command account mismatch');
    }
  }

  bool verifyReceipt(Object? response) {
    if (response is! Map ||
        response['ok'] != true ||
        response['requestId'] != payload['requestId'] ||
        response['subscriberId'] != payload['subscriberId'] ||
        response['generatorId'] != generatorId ||
        response['replayed'] is! bool) {
      throw const FormatException('Invalid line move receipt');
    }
    return response['replayed'] as bool;
  }
}
