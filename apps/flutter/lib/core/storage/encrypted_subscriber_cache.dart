import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../features/auth/data/staging_config.dart';
import '../../features/auth/domain/operator_account.dart';
import '../../features/subscribers/domain/subscriber.dart';

/// A complete, historical list, never a current balance or permission grant.
class CachedSubscriberSnapshot {
  CachedSubscriberSnapshot({
    required this.epoch,
    required this.capturedAt,
    required List<Subscriber> subscribers,
  }) : subscribers = List.unmodifiable(subscribers);

  final int epoch;
  final DateTime capturedAt;
  final List<Subscriber> subscribers;
}

/// SQLite stores only a keyed scope identifier and authenticated ciphertext.
/// Caller must supply a device-protected key and use an app-private database.
/// No offline authentication, financial writes, or automatic network replay.
class EncryptedSubscriberCache {
  EncryptedSubscriberCache(this._db, StagingConfig config, this._key)
    : _project = Uri.parse(config.url).host {
    final version = _db.select('PRAGMA user_version').single.values.first;
    if (version != 0 && version != 1) {
      throw StateError('Unsupported local cache schema');
    }
    if (version == 0) {
      _db.execute('BEGIN IMMEDIATE');
      try {
        _db.execute(
          'CREATE TABLE subscriber_snapshot ('
          'scope TEXT PRIMARY KEY NOT NULL, envelope TEXT NOT NULL)',
        );
        _db.execute('PRAGMA user_version = 1');
        _db.execute('COMMIT');
      } catch (_) {
        _db.execute('ROLLBACK');
        rethrow;
      }
    }
  }

  final Database _db;
  final SecretKey _key;
  final String _project;
  final _cipher = AesGcm.with256bits();
  bool _busy = false;

  static const maxSubscribers = 10000;
  static const maxBytes = 8 * 1024 * 1024;
  static const maxAge = Duration(hours: 24);

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('Local cache busy');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<String> _scope(OperatorAccount account) async {
    if (account.role != OperatorRole.owner) {
      throw StateError('Owner-only historical cache');
    }
    final mac = await Hmac.sha256().calculateMac(
      utf8.encode(
        jsonEncode([
          'moldatk-subscriber-cache-v1',
          _project,
          account.generatorId,
          account.userId,
        ]),
      ),
      secretKey: _key,
    );
    return base64Url.encode(mac.bytes);
  }

  List<Subscriber> _decodeRows(Object? value, OperatorAccount account) {
    if (value is! List || value.length > maxSubscribers) {
      throw const FormatException('Invalid cache snapshot');
    }
    final seen = <String>{};
    final result = <Subscriber>[];
    for (final row in value) {
      if (row is! Map) throw const FormatException('Invalid cached row');
      final subscriber = Subscriber.fromRow(
        Map<String, dynamic>.from(row),
        expectedGeneratorId: account.generatorId,
      );
      if (!seen.add(subscriber.id)) {
        throw const FormatException('Duplicate cached subscriber');
      }
      result.add(subscriber);
    }
    return result;
  }

  String? _envelope(String scope) {
    final rows = _db.select(
      'SELECT envelope FROM subscriber_snapshot WHERE scope = ?',
      [scope],
    );
    if (rows.isEmpty) return null;
    final raw = rows.single['envelope'];
    if (raw is! String) {
      throw const FormatException('Invalid cache envelope');
    }
    return raw;
  }

  Future<CachedSubscriberSnapshot?> _read(
    OperatorAccount account,
    String scope,
  ) => _decode(account, scope, _envelope(scope));

  Future<CachedSubscriberSnapshot?> _decode(
    OperatorAccount account,
    String scope,
    String? raw,
  ) async {
    if (raw == null) return null;
    if (raw.length > maxBytes * 2) {
      throw const FormatException('Invalid cache envelope');
    }
    final envelope = jsonDecode(raw);
    if (envelope is! Map ||
        envelope['v'] != 1 ||
        envelope['nonce'] is! String ||
        envelope['cipherText'] is! String ||
        envelope['mac'] is! String) {
      throw const FormatException('Invalid encrypted snapshot');
    }
    final nonce = base64Decode(envelope['nonce'] as String);
    final mac = base64Decode(envelope['mac'] as String);
    final ciphertext = base64Decode(envelope['cipherText'] as String);
    if (nonce.length != 12 ||
        mac.length != 16 ||
        ciphertext.length > maxBytes) {
      throw const FormatException('Invalid cache ciphertext');
    }
    final clear = await _cipher.decrypt(
      SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
      secretKey: _key,
      aad: utf8.encode(scope),
    );
    final value = jsonDecode(utf8.decode(clear));
    if (value is! Map ||
        value['v'] != 1 ||
        value['epoch'] is! int ||
        (value['epoch'] as int) < 0 ||
        value['capturedAtMs'] is! int) {
      throw const FormatException('Invalid cached snapshot metadata');
    }
    return CachedSubscriberSnapshot(
      epoch: value['epoch'] as int,
      capturedAt: DateTime.fromMillisecondsSinceEpoch(
        value['capturedAtMs'] as int,
        isUtc: true,
      ),
      subscribers: _decodeRows(value['subscribers'], account),
    );
  }

  /// Replace only with a full, authorized snapshot. No partial page caching.
  Future<void> replace({
    required OperatorAccount account,
    required int epoch,
    required DateTime capturedAt,
    required List<Subscriber> subscribers,
  }) => _exclusive(() async {
    if (epoch < 0 || subscribers.length > maxSubscribers) {
      throw const FormatException('Invalid snapshot metadata');
    }
    final scope = await _scope(account);
    final rows = [for (final s in subscribers) s.toCacheRow()];
    _decodeRows(rows, account);
    final baseline = _envelope(scope);
    final existing = await _decode(account, scope, baseline);
    if (existing != null &&
        (epoch < existing.epoch ||
            (epoch == existing.epoch &&
                capturedAt.isBefore(existing.capturedAt)))) {
      throw StateError('Stale local snapshot');
    }
    final clear = utf8.encode(
      jsonEncode({
        'v': 1,
        'epoch': epoch,
        'capturedAtMs': capturedAt.millisecondsSinceEpoch,
        'subscribers': rows,
      }),
    );
    if (clear.length > maxBytes) {
      throw const FormatException('Snapshot too large');
    }
    final box = await _cipher.encrypt(
      clear,
      secretKey: _key,
      aad: utf8.encode(scope),
    );
    final envelope = jsonEncode({
      'v': 1,
      'nonce': base64Encode(box.nonce),
      'cipherText': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    });
    // Encryption awaits asynchronous work. Another cache instance may have
    // updated or purged this scope in the meantime. Compare the exact envelope
    // atomically in SQLite instead of overwriting a concurrent writer.
    if (baseline == null) {
      _db.execute(
        'INSERT INTO subscriber_snapshot(scope, envelope) VALUES (?, ?) '
        'ON CONFLICT(scope) DO NOTHING',
        [scope, envelope],
      );
    } else {
      _db.execute(
        'UPDATE subscriber_snapshot SET envelope = ? '
        'WHERE scope = ? AND envelope = ?',
        [envelope, scope, baseline],
      );
    }
    if (_db.select('SELECT changes()').single.values.first != 1) {
      throw StateError('Concurrent local snapshot update; retry required');
    }
  });

  /// Caller must already have fresh authorization and a verified epoch.
  /// Stale or future-dated snapshots are not exposed.
  Future<CachedSubscriberSnapshot?> read({
    required OperatorAccount account,
    required int expectedEpoch,
    required DateTime now,
  }) => _exclusive(() async {
    final scope = await _scope(account);
    final snapshot = await _read(account, scope);
    if (snapshot == null || snapshot.epoch != expectedEpoch) return null;
    final age = now.difference(snapshot.capturedAt);
    if (age.isNegative || age >= maxAge) return null;
    return snapshot;
  });

  /// Remove only the obsolete epoch observed by the caller. A concurrent
  /// refresh of a newer epoch must survive this cleanup.
  Future<void> purgeEpoch(OperatorAccount account, int epoch) =>
      _exclusive(() async {
        final scope = await _scope(account);
        final baseline = _envelope(scope);
        if (baseline == null) return;
        final snapshot = await _decode(account, scope, baseline);
        if (snapshot?.epoch != epoch) return;
        _db.execute(
          'DELETE FROM subscriber_snapshot WHERE scope = ? AND envelope = ?',
          [scope, baseline],
        );
      });

  Future<void> purge(OperatorAccount account) => _exclusive(() async {
    final scope = await _scope(account);
    _db.execute('DELETE FROM subscriber_snapshot WHERE scope = ?', [scope]);
  });
}
