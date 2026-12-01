import 'dart:convert';

import '../../../core/storage/encrypted_subscriber_cache.dart';
import '../../auth/domain/operator_account.dart';
import '../../auth/domain/session_controller.dart';
import '../domain/subscriber.dart';
import 'subscriber_draft_reader.dart';

typedef SnapshotPageReader =
    Future<SubscriberPage> Function(
      OperatorAccount account,
      String? afterId,
      int pageSize,
    );

/// Two bounded complete reads with reset-epoch checks. This detects observed
/// mutations, but is not a transactional server snapshot. Historical only.
class SubscriberSnapshotSync {
  SubscriberSnapshotSync(
    this._session,
    this._cache,
    this._readEpoch,
    this._readPage, {
    DateTime Function()? clock,
    this.readTimeout = const Duration(seconds: 20),
  }) : _clock = clock ?? DateTime.now;

  final SessionController _session;
  final EncryptedSubscriberCache _cache;
  final Future<Object?> Function(OperatorAccount) _readEpoch;
  final SnapshotPageReader _readPage;
  final DateTime Function() _clock;
  final Duration readTimeout;
  bool _busy = false;
  static const pageSize = 100;
  static const maxPages = 101;

  Future<int> _epoch(OperatorAccount account) async =>
      SubscriberDraftReader.decodeEpoch(
        await _readEpoch(account).timeout(readTimeout),
      );

  Future<List<Subscriber>> _scan(OperatorAccount account) async {
    final items = <Subscriber>[];
    final seen = <String>{};
    final cursors = <String>{};
    String? cursor;
    for (var page = 0; page < maxPages; page++) {
      final result = await _readPage(
        account,
        cursor,
        pageSize,
      ).timeout(readTimeout);
      if (result.items.length > pageSize ||
          (result.nextCursor != null &&
              (result.items.length != pageSize ||
                  result.nextCursor != result.items.last.id))) {
        throw const FormatException('Invalid complete page');
      }
      var previous = cursor;
      for (final sub in result.items) {
        if (sub.generatorId != account.generatorId ||
            (previous != null && sub.id.compareTo(previous) <= 0) ||
            !seen.add(sub.id)) {
          throw const FormatException('Invalid snapshot scope or order');
        }
        previous = sub.id;
        items.add(sub);
        if (items.length > EncryptedSubscriberCache.maxSubscribers) {
          throw StateError('Snapshot exceeds cache capacity');
        }
      }
      if (result.nextCursor == null) return items;
      if (!cursors.add(result.nextCursor!)) {
        throw const FormatException('Repeated snapshot cursor');
      }
      cursor = result.nextCursor;
    }
    throw StateError('Snapshot pagination did not finish');
  }

  String _signature(List<Subscriber> items) =>
      jsonEncode(items.map((s) => s.toCacheRow()).toList());

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Snapshot sync busy');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<int> refresh() => _exclusive(() async {
    final candidate = await _session.readAuthorized((account) async {
      if (account.role != OperatorRole.owner) {
        throw StateError('Owner required');
      }
      final capturedAt = _clock().toUtc();
      final epoch = await _epoch(account);
      final first = await _scan(account);
      if (await _epoch(account) != epoch) {
        throw StateError('Reset during snapshot');
      }
      final second = await _scan(account);
      if (await _epoch(account) != epoch ||
          _signature(first) != _signature(second)) {
        throw StateError('Snapshot changed; retry required');
      }
      return (account, epoch, capturedAt, second);
    });
    final (owner, epoch, capturedAt, rows) = candidate;
    // Do not persist results from an invalidated login or expired subscription.
    return _session.readAuthorized((account) async {
      if (account.userId != owner.userId ||
          account.generatorId != owner.generatorId ||
          account.role != OperatorRole.owner ||
          await _epoch(account) != epoch) {
        throw StateError('Snapshot scope changed');
      }
      await _cache.replace(
        account: account,
        epoch: epoch,
        capturedAt: capturedAt,
        subscribers: rows,
      );
      // A reset may occur while encryption and persistence are in progress.
      // Do not report a successful refresh or retain the obsolete snapshot.
      if (await _epoch(account) != epoch) {
        await _cache.purgeEpoch(account, epoch);
        throw StateError('Reset during snapshot persistence');
      }
      return rows.length;
    });
  });

  /// Requires online access and current reset epoch. Never an offline grant.
  Future<CachedSubscriberSnapshot?> readHistorical() => _exclusive(
    () => _session.readAuthorized((account) async {
      if (account.role != OperatorRole.owner) {
        throw StateError('Owner required');
      }
      final epoch = await _epoch(account);
      final result = await _cache.read(
        account: account,
        expectedEpoch: epoch,
        now: _clock().toUtc(),
      );
      if (await _epoch(account) != epoch) {
        throw StateError('Reset during cache read');
      }
      return result;
    }),
  );
}
