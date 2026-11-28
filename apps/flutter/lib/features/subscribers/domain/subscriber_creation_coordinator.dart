import '../../auth/domain/operator_account.dart';
import '../../auth/domain/session_controller.dart';
import '../data/pending_subscriber_creation_store.dart';
import 'subscriber_create_command.dart';
import 'subscriber_create_intent.dart';

typedef CreationDispatch =
    Future<Object?> Function(
      OperatorAccount account,
      SubscriberCreateIntent intent,
    );

class SubscriberCreationCoordinator {
  SubscriberCreationCoordinator(
    this._session,
    this._store,
    this._readEpoch,
    this._dispatch,
  );

  final SessionController _session;
  final PendingSubscriberCreationStore _store;
  final Future<Object?> Function(OperatorAccount) _readEpoch;
  final CreationDispatch _dispatch;
  bool _busy = false;

  Future<SubscriberCreateReceipt> create(SubscriberCreateCommand command) =>
      _exclusive(() async {
        final intent = await _session.readAuthorized((account) async {
          if (command.actorId != account.userId ||
              command.generatorId != account.generatorId) {
            throw StateError('Draft identity mismatch');
          }
          final intent = await SubscriberCreateIntent.prepare(
            account: account,
            command: command,
            readState: (_) => _readEpoch(account),
          );
          await _store.stage(account, intent);
          return intent;
        });
        return _send(intent);
      });

  /// Explicit operator retry only; always reuses the exact original command.
  /// If not previously committed, this request can create the subscriber.
  Future<SubscriberCreateReceipt> retryPending() => _exclusive(() async {
    final intent = await _session.readAuthorized(_store.load);
    if (intent == null) throw StateError('No pending creation');
    return _send(intent);
  });

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Creation already in progress');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<SubscriberCreateReceipt> _send(SubscriberCreateIntent intent) async {
    final reply = await _session.writeAuthorized((account) async {
      intent.assertAccount(account);
      final value = await _dispatch(account, intent);
      intent.receipt(value);
      return value;
    });
    try {
      return await _session.readAuthorized((account) async {
        await _store.resolve(account, intent, reply);
        return intent.receipt(reply);
      });
    } catch (_) {
      throw const WriteOutcomeUnknown();
    }
  }
}
