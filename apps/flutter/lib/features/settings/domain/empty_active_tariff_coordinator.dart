import 'dart:convert';

import '../../auth/domain/operator_account.dart';
import '../../auth/domain/session_controller.dart';
import '../data/pending_empty_active_tariff_store.dart';
import 'empty_active_tariff_command.dart';

typedef EmptyActiveTariffDispatch =
    Future<Object?> Function(OperatorAccount, EmptyActiveTariffCommand);

class EmptyActiveTariffCoordinator {
  EmptyActiveTariffCoordinator(this._session, this._store, this._dispatch);

  final SessionController _session;
  final PendingEmptyActiveTariffStore _store;
  final EmptyActiveTariffDispatch _dispatch;
  bool _busy = false;

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Active tariff edit already in progress');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<DateTime> save(EmptyActiveTariffCommand command) =>
      _exclusive(() async {
        await _session.readAuthorized(
          (account) => _store.stage(account, command),
        );
        return _send(command);
      });

  /// Explicit retry of the exact confirmed pending request, never a new activation.
  Future<DateTime> retry(EmptyActiveTariffCommand confirmed) =>
      _exclusive(() => _send(confirmed));

  Future<DateTime> _send(EmptyActiveTariffCommand command) async {
    final reply = await _session.writeAuthorized((account) async {
      command.assertAccount(account);
      final saved = await _store.load(account);
      if (saved == null ||
          jsonEncode(saved.toRecoveryJson()) !=
              jsonEncode(command.toRecoveryJson())) {
        throw StateError('Active tariff edit request changed');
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
