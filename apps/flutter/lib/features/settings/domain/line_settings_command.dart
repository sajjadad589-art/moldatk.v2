import 'dart:math';

import '../../auth/domain/operator_account.dart';
import '../../subscribers/domain/subscriber_draft.dart';

/// Creation or non-financial metadata edit, scoped to a verified snapshot.
class LineSettingsCommand {
  LineSettingsCommand._(
    this.actorId,
    this.generatorId,
    this.epoch,
    this.payload,
  );

  final String actorId;
  final String generatorId;
  final int epoch;
  final Map<String, Object?> payload;

  factory LineSettingsCommand.prepare({
    required OperatorAccount account,
    required SubscriberDraftContext options,
    required String name,
    required String zone,
    required String technician,
    required int capacity,
    String? lineId,
  }) {
    final epoch = options.syncEpoch;
    final label = name.trim();
    final region = zone.trim();
    final tech = technician.trim();
    if (account.role != OperatorRole.owner ||
        options.actorId != account.userId ||
        options.generatorId != account.generatorId ||
        epoch == null ||
        epoch < 0 ||
        label.isEmpty ||
        label.runes.length > 100 ||
        region.runes.length > 200 ||
        tech.runes.length > 100 ||
        capacity <= 0 ||
        capacity > 999999) {
      throw const FormatException('Invalid line settings');
    }
    String? version;
    if (lineId == null) {
      if (options.lines.any(
        (line) => line.name.trim().toLowerCase() == label.toLowerCase(),
      )) {
        throw const FormatException('Duplicate line name');
      }
    } else {
      final matches = options.lines.where((line) => line.id == lineId);
      if (matches.length != 1) {
        throw const FormatException('Unknown line');
      }
      final line = matches.single;
      final metadata = line.metadata;
      if (metadata == null ||
          label != line.name ||
          capacity < metadata.load) {
        throw const FormatException('Line edit requires review');
      }
      version = metadata.updatedAt;
    }
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final id =
        '${h.substring(0, 8)}-${h.substring(8, 12)}-'
        '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
    return LineSettingsCommand._(
      account.userId,
      account.generatorId,
      epoch,
      Map.unmodifiable({
        'requestId': id,
        'mode': lineId == null ? 'create' : 'edit',
        'lineId': lineId,
        'name': label,
        'zone': region,
        'technician': tech,
        'capacity': capacity,
        'expectedUpdatedAt': version,
      }),
    );
  }

  void assertAccount(OperatorAccount account) {
    if (account.role != OperatorRole.owner ||
        account.userId != actorId ||
        account.generatorId != generatorId) {
      throw StateError('Line settings account mismatch');
    }
  }

  Map<String, String> get headers =>
      Map.unmodifiable({'x-moldatk-sync-epoch': epoch.toString()});

  Map<String, Object?> get arguments =>
      Map.unmodifiable({'p_command': payload, 'p_expected_epoch': epoch});

  bool verifyReceipt(Object? response) {
    final id = payload['lineId'] ?? 'flutter-line-${payload['requestId']}';
    if (response is! Map ||
        response['ok'] != true ||
        response['generatorId'] != generatorId ||
        response['requestId'] != payload['requestId'] ||
        response['lineId'] != id ||
        response['name'] != payload['name'] ||
        response['zone'] != payload['zone'] ||
        response['technician'] != payload['technician'] ||
        response['capacity'] is! int ||
        response['capacity'] != payload['capacity'] ||
        response['replayed'] is! bool) {
      throw const FormatException('Invalid line settings receipt');
    }
    final version = response['updatedAt'];
    if (version is! String ||
        DateTime.tryParse(version) == null ||
        !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(version)) {
      throw const FormatException('Invalid line settings version');
    }
    return response['replayed'] as bool;
  }
}
