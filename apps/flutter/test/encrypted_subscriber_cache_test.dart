import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/core/storage/encrypted_subscriber_cache.dart';
import 'package:moldatk_flutter/features/auth/domain/operator_account.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber.dart';
import 'package:sqlite3/sqlite3.dart';

import 'payment_command_test.dart' as fixture;
import 'secure_session_store_test.dart' as storage;

void main() {
  late Database db;
  late EncryptedSubscriberCache cache;
  final time = DateTime.utc(2026, 11, 28);
  final owner = fixture.owner;
  final subscriber = Subscriber.fromRow({
    'id': 's',
    'generator_id': 'g',
    'code': '42',
    'full_name': 'Private fixture name',
    'phone': '07701234567',
    'amperes': 5,
    'line_name': 'A',
    'is_exempted': false,
  }, expectedGeneratorId: 'g');
  final other = OperatorAccount.fromJson({
    'userId': 'other',
    'generatorId': 'g',
    'generatorName': 'Fixture',
    'role': 'generator_admin',
  });

  setUp(() {
    db = sqlite3.openInMemory();
    cache = EncryptedSubscriberCache(
      db,
      storage.config('abcdefghijklmnopqrst'),
      SecretKey(List.filled(32, 7)),
    );
  });

  tearDown(() => db.close());

  Future<void> save({int epoch = 1}) => cache.replace(
    account: owner,
    epoch: epoch,
    capturedAt: time,
    subscribers: [subscriber],
  );

  test('encrypted snapshot round trips but no plaintext in SQLite', () async {
    await save();
    final raw = db.select('SELECT * FROM subscriber_snapshot').single;
    expect(raw.toString(), isNot(contains(subscriber.name)));
    expect(raw.toString(), isNot(contains(subscriber.phone)));
    final read = await cache.read(account: owner, expectedEpoch: 1, now: time);
    expect(read?.subscribers.single.name, subscriber.name);
    expect(read?.subscribers.single.phone, subscriber.phone);
  });

  test('wrong owner, old epoch and expired snapshot cannot be read', () async {
    await save();
    expect(
      await cache.read(account: other, expectedEpoch: 1, now: time),
      isNull,
    );
    expect(
      await cache.read(account: owner, expectedEpoch: 2, now: time),
      isNull,
    );
    expect(
      await cache.read(
        account: owner,
        expectedEpoch: 1,
        now: time.add(const Duration(hours: 24)),
      ),
      isNull,
    );
    await save(epoch: 2);
    await expectLater(save(), throwsStateError);
  });

  test('tampered ciphertext is rejected and purge removes snapshot', () async {
    await save();
    db.execute('UPDATE subscriber_snapshot SET envelope = ?', [
      '{"v":1,"nonce":"AAAAAAAAAAAAAAAA","cipherText":"AQ==","mac":"AAAAAAAAAAAAAAAAAAAAAA=="}',
    ]);
    await expectLater(
      cache.read(account: owner, expectedEpoch: 1, now: time),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
    await cache.purge(owner);
    expect(
      await cache.read(account: owner, expectedEpoch: 1, now: time),
      isNull,
    );
  });

  test(
    'concurrent cache instances cannot overwrite a newer snapshot',
    () async {
      await save();
      final otherCache = EncryptedSubscriberCache(
        db,
        storage.config('abcdefghijklmnopqrst'),
        SecretKey(List.filled(32, 7)),
      );

      Future<bool> attempt(EncryptedSubscriberCache target, int epoch) async {
        try {
          await target.replace(
            account: owner,
            epoch: epoch,
            capturedAt: time,
            subscribers: [subscriber],
          );
          return true;
        } on StateError {
          return false;
        }
      }

      final results = await Future.wait([
        attempt(cache, 3),
        attempt(otherCache, 2),
      ]);
      expect(results.any((success) => success), isTrue);
      if (results.first) {
        expect(
          await cache.read(account: owner, expectedEpoch: 3, now: time),
          isNotNull,
        );
      } else {
        expect(
          await cache.read(account: owner, expectedEpoch: 2, now: time),
          isNotNull,
        );
        expect(await attempt(cache, 3), isTrue);
      }
      await expectLater(save(epoch: 2), throwsStateError);
    },
  );
}
