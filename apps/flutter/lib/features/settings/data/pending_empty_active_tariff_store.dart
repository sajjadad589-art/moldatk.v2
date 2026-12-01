import 'dart:convert';

import '../../auth/data/secure_session_store.dart';
import '../../auth/data/staging_config.dart';
import '../../auth/domain/operator_account.dart';
import '../domain/empty_active_tariff_command.dart';

/// One unresolved active tariff edit per staging account. Preserve receipt before clearing.
class PendingEmptyActiveTariffStore {
  PendingEmptyActiveTariffStore(StagingConfig config, this._storage)
    : _project = Uri.parse(config.url).host;

  final String _project;
  final SecretStorage _storage;
  bool _busy = false;

  String _key(OperatorAccount account) {
    if (account.role != OperatorRole.owner) throw StateError('Owner required');
    final scope = base64Url.encode(
      utf8.encode(jsonEncode([account.generatorId, account.userId])),
    );
    return 'moldatk.empty-active-tariff.v1.$_project.$scope';
  }

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Active tariff edit storage busy');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<EmptyActiveTariffCommand?> _read(OperatorAccount account) async {
    final value = await _storage.read(_key(account));
    if (value == null) return null;
    if (value.length > 64000) {
      throw const FormatException('Active tariff edit record too large');
    }
    return EmptyActiveTariffCommand.restore(
      jsonDecode(value),
      account: account,
    );
  }

  Future<EmptyActiveTariffCommand?> load(OperatorAccount account) =>
      _exclusive(() => _read(account));

  Future<void> stage(
    OperatorAccount account,
    EmptyActiveTariffCommand command,
  ) => _exclusive(() async {
    command.assertAccount(account);
    final key = _key(account);
    if (await _read(account) != null ||
        await _storage.read('$key.receipt.${command.payload['requestId']}') !=
            null) {
      throw StateError('Active tariff edit already pending or archived');
    }
    final encoded = jsonEncode(command.toRecoveryJson());
    EmptyActiveTariffCommand.restore(jsonDecode(encoded), account: account);
    if (encoded.length > 64000) {
      throw const FormatException('Active tariff edit record too large');
    }
    await _storage.write(key, encoded);
    if (await _storage.read(key) != encoded) {
      throw StateError('Active tariff edit record not verified');
    }
  });

  Future<void> resolve(
    OperatorAccount account,
    EmptyActiveTariffCommand command,
    Object? response,
  ) => _exclusive(() async {
    command.assertAccount(account);
    final key = _key(account);
    final saved = await _read(account);
    final encoded = jsonEncode(command.toRecoveryJson());
    if (saved == null || jsonEncode(saved.toRecoveryJson()) != encoded) {
      throw StateError('Pending active tariff edit changed');
    }
    command.verifyReceipt(account, response);
    final archiveKey = '$key.receipt.${command.payload['requestId']}';
    final archive = jsonEncode({
      'command': command.toRecoveryJson(),
      'receipt': response,
    });
    if (archive.length > 80000) {
      throw const FormatException('Active tariff edit archive too large');
    }
    final old = await _storage.read(archiveKey);
    if (old != null) {
      if (old.length > 80000) {
        throw const FormatException('Active tariff edit archive too large');
      }
      final value = jsonDecode(old);
      if (value is! Map || jsonEncode(value['command']) != encoded) {
        throw StateError('Active tariff edit archive mismatch');
      }
      final previous = command.verifyReceipt(account, value['receipt']);
      final current = command.verifyReceipt(account, response);
      if (previous != current) {
        throw StateError('Active tariff edit receipt timestamp changed');
      }
    }
    await _storage.write(archiveKey, archive);
    if (await _storage.read(archiveKey) != archive) {
      throw StateError('Active tariff edit archive not verified');
    }
    await _storage.delete(key);
    if (await _storage.read(key) != null) {
      throw StateError('Active tariff edit slot not cleared');
    }
  });
}
