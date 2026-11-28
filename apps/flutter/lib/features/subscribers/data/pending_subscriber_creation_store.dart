import 'dart:convert';

import '../../auth/data/secure_session_store.dart';
import '../../auth/data/staging_config.dart';
import '../../auth/domain/operator_account.dart';
import '../domain/subscriber_create_intent.dart';

/// One durable creation request per owner/project. Retain on uncertainty.
class PendingSubscriberCreationStore {
  PendingSubscriberCreationStore(StagingConfig config, this._storage)
    : _project = Uri.parse(config.url).host;

  final String _project;
  final SecretStorage _storage;
  bool _busy = false;

  String _key(OperatorAccount account) {
    if (account.role != OperatorRole.owner) throw StateError('Owner required');
    final scope = base64Url.encode(
      utf8.encode(jsonEncode([account.generatorId, account.userId])),
    );
    return 'moldatk.pending-create.v1.$_project.$scope';
  }

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Creation store busy');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<SubscriberCreateIntent?> _read(OperatorAccount account) async {
    final raw = await _storage.read(_key(account));
    if (raw == null) return null;
    if (raw.length > 16000) throw const FormatException('Creation too large');
    return SubscriberCreateIntent.restore(jsonDecode(raw), account);
  }

  Future<SubscriberCreateIntent?> load(OperatorAccount account) =>
      _exclusive(() => _read(account));

  Future<void> stage(OperatorAccount account, SubscriberCreateIntent intent) =>
      _exclusive(() async {
        intent.assertAccount(account);
        if (await _read(account) != null) {
          throw StateError('Resolve the previous creation first');
        }
        final encoded = jsonEncode(intent.command.toRecoveryJson());
        // Reject unbound or malformed commands before any write.
        SubscriberCreateIntent.restore(jsonDecode(encoded), account);
        if (encoded.length > 16000) {
          throw const FormatException('Creation too large');
        }
        await _storage.write(_key(account), encoded);
        if (await _storage.read(_key(account)) != encoded) {
          throw StateError('Creation was not saved');
        }
      });

  Future<void> resolve(
    OperatorAccount account,
    SubscriberCreateIntent intent,
    Object? response,
  ) => _exclusive(() async {
    intent.assertAccount(account);
    final saved = await _read(account);
    if (saved == null ||
        jsonEncode(saved.command.toRecoveryJson()) !=
            jsonEncode(intent.command.toRecoveryJson())) {
      throw StateError('Creation recovery mismatch');
    }
    intent.receipt(response);
    await _storage.delete(_key(account));
    if (await _storage.read(_key(account)) != null) {
      throw StateError('Creation slot was not cleared');
    }
  });
}
