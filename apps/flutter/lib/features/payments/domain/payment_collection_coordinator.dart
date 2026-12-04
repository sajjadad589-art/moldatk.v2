import 'dart:convert';

import '../../auth/domain/operator_account.dart';
import '../../auth/domain/session_controller.dart';
import '../data/pending_payment_store.dart';
import 'payment_command.dart';

typedef PaymentDispatch =
    Future<Object?> Function(OperatorAccount account, PaymentCommand command);

/// Stages and reconciles an immutable payment request.
class PaymentCollectionCoordinator {
  PaymentCollectionCoordinator(this._session, this._store, this._dispatch);

  final SessionController _session;
  final PendingPaymentStore _store;
  final PaymentDispatch _dispatch;
  bool _busy = false;

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Collection already in progress');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<VerifiedPaymentReceipt> collect(PaymentCommand command) =>
      _exclusive(() async {
        await _session.readAuthorized((account) async {
          command.assertAccount(account);
          await _store.stageNew(account, command);
        });
        return _send(command);
      });

  /// Save an already confirmed draft before any network request.
  /// This authorizes local storage only, never a server mutation.
  Future<void> queueConfirmed(PaymentCommand command) => _exclusive(() async {
    final account = _session.account;
    if (_session.busy || account == null) {
      throw StateError('A recently verified owner session is required');
    }
    command.assertAccount(account);
    await _store.stageNew(account, command);
  });

  /// User-confirmed retry of the exact saved command. The server checks the
  /// original epoch, ledger, version and idempotency key before any write.
  /// A committed request is archived without dispatch. A reversed one is blocked.
  Future<VerifiedPaymentReceipt> retryPending({
    required PaymentCommand confirmed,
    required PaymentDispatch lookup,
  }) => _exclusive(() async {
    final status = await _session.readAuthorized((account) async {
      confirmed.assertAccount(account);
      final pending = await _store.load(account);
      if (pending == null ||
          jsonEncode(pending.toRecoveryJson()) !=
              jsonEncode(confirmed.toRecoveryJson())) {
        throw StateError('Pending payment changed');
      }
      final value = await lookup(account, pending);
      if (value is! Map ||
          value['requestId'] != confirmed.payload['requestId']) {
        throw const FormatException('Invalid retry status');
      }
      if (value['state'] == 'committed') {
        VerifiedPaymentReceipt.decode(value['receipt'], command: confirmed);
      } else if (value['state'] != 'unconfirmed' ||
          value.containsKey('receipt')) {
        throw StateError('Payment cannot be retried');
      }
      return value;
    });
    if (status['state'] == 'committed') {
      return _archive(confirmed, status['receipt']);
    }
    return _send(confirmed);
  });

  Future<VerifiedPaymentReceipt> _send(PaymentCommand command) async {
    final reply = await _session.writeAuthorized((account) async {
      command.assertAccount(account);
      final pending = await _store.load(account);
      if (pending == null ||
          jsonEncode(pending.toRecoveryJson()) !=
              jsonEncode(command.toRecoveryJson())) {
        throw StateError('Pending command changed before dispatch');
      }
      final response = await _dispatch(account, command);
      VerifiedPaymentReceipt.decode(response, command: command);
      return response;
    });
    return _archive(command, reply);
  }

  Future<VerifiedPaymentReceipt> _archive(
    PaymentCommand command,
    Object? reply,
  ) async {
    try {
      return await _session.readAuthorized((account) async {
        command.assertAccount(account);
        final pending = await _store.load(account);
        if (pending == null ||
            jsonEncode(pending.toRecoveryJson()) !=
                jsonEncode(command.toRecoveryJson())) {
          throw StateError('Pending command changed before archive');
        }
        return _store.resolve(account, reply, expectedCommand: command);
      });
    } catch (_) {
      throw const WriteOutcomeUnknown();
    }
  }
}
