import 'dart:convert';

import '../../auth/domain/operator_account.dart';
import '../../auth/domain/session_controller.dart';
import '../data/pending_initial_tariff_store.dart';
import 'initial_tariff_command.dart';

typedef InitialTariffDispatch =
    Future<Object?> Function(OperatorAccount, InitialTariffCommand);

class InitialTariffCoordinator {
  InitialTariffCoordinator(this._session, this._store, this._dispatch);

  final SessionController _session;
  final PendingInitialTariffStore _store;
  final InitialTariffDispatch _dispatch;
  bool _busy = false;

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Initial tariff already in progress');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<DateTime> save(InitialTariffCommand command) => _exclusive(() async {
    await _session.readAuthorized((account) => _store.stage(account, command));
    return _send(command);
  });

  /// Explicit retry of the exact confirmed pending request, never a new activation.
  Future<DateTime> retry(InitialTariffCommand confirmed) =>
      _exclusive(() => _send(confirmed));

  Future<DateTime> _send(InitialTariffCommand command) async {
    final reply = await _session.writeAuthorized((account) async {
      command.assertAccount(account);
      final saved = await _store.load(account);
      if (saved == null ||
          jsonEncode(saved.toRecoveryJson()) !=
              jsonEncode(command.toRecoveryJson())) {
        throw StateError('Initial tariff request changed');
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
