import 'dart:convert';

import '../../auth/data/secure_session_store.dart';
import '../../auth/data/staging_config.dart';
import '../../auth/domain/operator_account.dart';
import '../domain/payment_reversal_command.dart';

/// One encrypted unresolved reversal per project and owner.
class PendingReversalStore {
  PendingReversalStore(StagingConfig config, this._storage)
    : _project = Uri.parse(config.url).host;

  final String _project;
  final SecretStorage _storage;
  bool _busy = false;

  String _key(OperatorAccount account) {
    if (account.role != OperatorRole.owner) throw StateError('Owner required');
    final scope = base64Url.encode(
      utf8.encode(jsonEncode([account.generatorId, account.userId])),
    );
    return 'moldatk.pending-reversal.v1.$_project.$scope';
  }

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Reversal store busy');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<PaymentReversalCommand?> _read(OperatorAccount account) async {
    final raw = await _storage.read(_key(account));
    if (raw == null) return null;
    if (raw.length > 140000) {
      throw const FormatException('Reversal record too large');
    }
    return PaymentReversalCommand.restore(jsonDecode(raw), account: account);
  }

  Future<PaymentReversalCommand?> load(OperatorAccount account) =>
      _exclusive(() => _read(account));

  Future<void> stage(OperatorAccount account, PaymentReversalCommand command) =>
      _exclusive(() async {
        command.assertAccount(account);
        if (await _read(account) != null) {
          throw StateError('Recover previous reversal first');
        }
        final archiveKey =
            '${_key(account)}.receipt.${command.payload['requestId']}';
        if (await _storage.read(archiveKey) != null) {
          throw StateError('Reversal already archived');
        }
        final encoded = jsonEncode(command.toRecoveryJson());
        PaymentReversalCommand.restore(jsonDecode(encoded), account: account);
        if (encoded.length > 140000) {
          throw const FormatException('Reversal record too large');
        }
        await _storage.write(_key(account), encoded);
        if (await _storage.read(_key(account)) != encoded) {
          throw StateError('Reversal not saved');
        }
      });

  Future<void> resolve(
    OperatorAccount account,
    PaymentReversalCommand command,
    Object? receipt,
  ) => _exclusive(() async {
    command.assertAccount(account);
    final saved = await _read(account);
    final encoded = jsonEncode(command.toRecoveryJson());
    if (saved == null || jsonEncode(saved.toRecoveryJson()) != encoded) {
      throw StateError('Reversal recovery mismatch');
    }
    command.verifyReceipt(receipt);
    // Preserve the confirmed reversal separately from the original receipt.
    final archiveKey =
        '${_key(account)}.receipt.${command.payload['requestId']}';
    final archive = jsonEncode({
      'command': command.toRecoveryJson(),
      'receipt': receipt,
    });
    if (archive.length > 280000) {
      throw const FormatException('Reversal archive too large');
    }
    final existing = await _storage.read(archiveKey);
    if (existing != null) {
      if (existing.length > 280000) {
        throw const FormatException('Reversal archive too large');
      }
      final old = jsonDecode(existing);
      if (old is! Map || jsonEncode(old['command']) != encoded) {
        throw StateError('Reversal archive conflict');
      }
      command.verifyReceipt(old['receipt']);
    }
    await _storage.write(archiveKey, archive);
    if (await _storage.read(archiveKey) != archive) {
      throw StateError('Reversal archive not saved');
    }
    await _storage.delete(_key(account));
    if (await _storage.read(_key(account)) != null) {
      throw StateError('Reversal slot not cleared');
    }
  });
}
