import 'dart:convert';

import '../../auth/domain/operator_account.dart';
import '../../auth/domain/session_controller.dart';
import '../data/pending_month_activation_store.dart';
import 'month_activation_command.dart';

typedef MonthDispatch =
    Future<Object?> Function(OperatorAccount, MonthActivationCommand);

class MonthActivationCoordinator {
  MonthActivationCoordinator(this._session, this._store, this._dispatch);

  final SessionController _session;
  final PendingMonthActivationStore _store;
  final MonthDispatch _dispatch;
  bool _busy = false;

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Month activation already in progress');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<DateTime> save(MonthActivationCommand command) =>
      _exclusive(() async {
        await _session.readAuthorized(
          (account) => _store.stage(account, command),
        );
        return _send(command);
      });

  /// Explicit retry of the exact confirmed pending request, never a new activation.
  Future<DateTime> retry(MonthActivationCommand confirmed) =>
      _exclusive(() => _send(confirmed));

  Future<DateTime> _send(MonthActivationCommand command) async {
    final reply = await _session.writeAuthorized((account) async {
      command.assertAccount(account);
      final saved = await _store.load(account);
      if (saved == null ||
          jsonEncode(saved.toRecoveryJson()) !=
              jsonEncode(command.toRecoveryJson())) {
        throw StateError('Month request changed');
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
