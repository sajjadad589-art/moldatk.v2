import 'dart:convert';

import '../../auth/domain/operator_account.dart';
import '../../auth/domain/session_controller.dart';
import '../data/pending_reversal_store.dart';
import 'payment_reversal_command.dart';

typedef ReversalDispatch =
    Future<Object?> Function(
      OperatorAccount account,
      PaymentReversalCommand command,
    );

/// Requires one explicit action for each new reversal or exact retry.
class PaymentReversalCoordinator {
  PaymentReversalCoordinator(this._session, this._store, this._dispatch);

  final SessionController _session;
  final PendingReversalStore _store;
  final ReversalDispatch _dispatch;
  bool _busy = false;

  Future<bool> reverse(PaymentReversalCommand command) => _exclusive(() async {
    await _session.readAuthorized((account) async {
      command.assertAccount(account);
      await _store.stage(account, command);
    });
    return _send(command);
  });

  /// A retry may perform the reversal if the previous request never committed.
  /// It never constructs a new command or silently retries on network errors.
  Future<bool> retryPending() => _exclusive(() async {
    final command = await _session.readAuthorized(_store.load);
    if (command == null) throw StateError('No pending reversal');
    return _send(command);
  });

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Reversal in progress');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<bool> _send(PaymentReversalCommand command) async {
    final reply = await _session.writeAuthorized((account) async {
      command.assertAccount(account);
      final pending = await _store.load(account);
      if (pending == null ||
          jsonEncode(pending.toRecoveryJson()) !=
              jsonEncode(command.toRecoveryJson())) {
        throw StateError('Pending reversal changed before dispatch');
      }
      final response = await _dispatch(account, command);
      command.verifyReceipt(response);
      return response;
    });
    try {
      return await _session.readAuthorized((account) async {
        await _store.resolve(account, command, reply);
        return command.verifyReceipt(reply);
      });
    } catch (_) {
      throw const WriteOutcomeUnknown();
    }
  }
}
