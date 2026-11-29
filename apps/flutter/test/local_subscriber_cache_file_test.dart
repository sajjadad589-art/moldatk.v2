import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/core/storage/local_subscriber_cache_file.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber.dart';

import 'payment_command_test.dart' as fixture;
import 'secure_session_store_test.dart' as storage;

void main() {
  test(
    'private database reopens with same key and refuses missing key',
    () async {
      final dir = await Directory.systemTemp.createTemp('moldatk-cache-test-');
      try {
        final config = storage.config('abcdefghijklmnopqrst');
        final secrets = storage.MemoryStorage();
        final now = DateTime.utc(2026, 11, 29);
        final owner = fixture.owner;
        final sub = Subscriber.fromRow({
          'id': 's',
          'generator_id': 'g',
          'code': '1',
          'full_name': 'Private fixture',
          'phone': '07701234567',
          'amperes': 5,
          'line_name': 'A',
          'is_exempted': false,
        }, expectedGeneratorId: 'g');
        final first = LocalSubscriberCacheFile(
          config,
          secrets,
          directory: () async => dir,
        );
        await first.use(
          (cache) => cache.replace(
            account: owner,
            epoch: 1,
            capturedAt: now,
            subscribers: [sub],
          ),
        );
        final reopened = LocalSubscriberCacheFile(
          config,
          secrets,
          directory: () async => dir,
        );
        final snapshot = await reopened.use(
          (cache) => cache.read(account: owner, expectedEpoch: 1, now: now),
        );
        expect(snapshot?.subscribers.single.name, sub.name);
        final missing = LocalSubscriberCacheFile(
          config,
          storage.MemoryStorage(),
          directory: () async => dir,
        );
        await expectLater(missing.use((_) async => true), throwsStateError);
        final retained = await reopened.use(
          (cache) => cache.read(account: owner, expectedEpoch: 1, now: now),
        );
        expect(retained?.subscribers.single.id, 's');
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );
}
