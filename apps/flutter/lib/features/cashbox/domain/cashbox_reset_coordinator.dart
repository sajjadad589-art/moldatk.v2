import 'dart:convert';

import '../../auth/domain/operator_account.dart';
import '../../auth/domain/session_controller.dart';
import '../data/pending_cashbox_reset_store.dart';
import 'cashbox_reset_command.dart';
import 'cashbox_snapshot.dart';

typedef ResetDispatch =
    Future<Object?> Function(OperatorAccount, CashboxResetCommand);

class CashboxResetCoordinator {
  CashboxResetCoordinator(this._session, this._store, this._dispatch);

  final SessionController _session;
  final PendingCashboxResetStore _store;
  final ResetDispatch _dispatch;
  bool _busy = false;

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Reset already in progress');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<CashboxSnapshot> reset(CashboxResetCommand command) =>
      _exclusive(() async {
        await _session.readAuthorized(
          (account) => _store.stage(account, command),
        );
        return _send(command);
      });

  /// Explicit retry of the exact confirmed pending request, never a new reset.
  Future<CashboxSnapshot> retry(CashboxResetCommand confirmed) =>
      _exclusive(() => _send(confirmed));

  Future<CashboxSnapshot> _send(CashboxResetCommand command) async {
    final reply = await _session.writeAuthorized((account) async {
      command.assertAccount(account);
      final saved = await _store.load(account);
      if (saved == null ||
          jsonEncode(saved.toRecoveryJson()) !=
              jsonEncode(command.toRecoveryJson())) {
        throw StateError('Reset request changed');
      }
      final response = await _dispatch(account, command);
      command.verifyReceipt(account, response);
      return response;
    });
    try {
      return await _session.readAuthorized((account) async {
        await _store.resolve(account, command, reply);
        return command.verifyReceipt(account, reply);
      });
    } catch (_) {
      throw const WriteOutcomeUnknown();
    }
  }
}
