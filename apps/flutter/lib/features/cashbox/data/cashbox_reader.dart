import '../../auth/domain/operator_account.dart';
import '../../subscribers/data/subscriber_draft_reader.dart';
import '../domain/cashbox_snapshot.dart';

/// Uses the existing authoritative cashbox RPC, including reset semantics.
class CashboxReader {
  const CashboxReader(this._epoch, this._balance);

  final Future<Object?> Function(OperatorAccount) _epoch;
  final Future<Object?> Function(OperatorAccount) _balance;

  Future<CashboxSnapshot> read(OperatorAccount account) async {
    if (account.role != OperatorRole.owner) {
      throw StateError('Owner required');
    }
    final before = SubscriberDraftReader.decodeEpoch(await _epoch(account));
    final value = await _balance(account);
    final after = SubscriberDraftReader.decodeEpoch(await _epoch(account));
    if (before != after) throw StateError('Cashbox reset epoch changed');
    return CashboxSnapshot.decode(
      account: account,
      epoch: before,
      response: value,
      observedAt: DateTime.now(),
    );
  }
}
