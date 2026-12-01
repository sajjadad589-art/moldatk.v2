import 'dart:async';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/core/storage/encrypted_subscriber_cache.dart';
import 'package:moldatk_flutter/features/auth/domain/session_controller.dart';
import 'package:moldatk_flutter/features/subscribers/data/subscriber_snapshot_sync.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber.dart';
import 'package:sqlite3/sqlite3.dart';

import 'payment_command_test.dart' as fixture;
import 'payment_recovery_coordinator_test.dart' as recovery;
import 'secure_session_store_test.dart' as storage;
import 'session_controller_test.dart' as session;

Subscriber sub(String id, {String name = 'Fixture'}) => Subscriber.fromRow({
  'id': id,
  'generator_id': 'g',
  'code': id,
  'full_name': name,
  'phone': '',
  'amperes': 5,
  'line_name': 'A',
  'is_exempted': false,
}, expectedGeneratorId: 'g');

void main() {
  late Database db;
  late EncryptedSubscriberCache cache;
  late SessionController controller;
  final time = DateTime.utc(2026, 11, 29);

  setUp(() async {
    db = sqlite3.openInMemory();
    cache = EncryptedSubscriberCache(
      db,
      storage.config('abcdefghijklmnopqrst'),
      SecretKey(List.filled(32, 7)),
    );
    controller = SessionController(recovery.RecoveryGateway());
    await session.login(controller);
  });

  tearDown(() {
    controller.dispose();
    db.close();
  });

  test(
    'stable complete scan persists all pages, then checks cache epoch',
    () async {
      final all = List.generate(101, (i) => sub(i.toString().padLeft(3, '0')));
      var reads = 0;
      final sync = SubscriberSnapshotSync(
        controller,
        cache,
        (_) async => {'authorized': true, 'epoch': 1},
        (_, cursor, size) async {
          reads++;
          expect(size, 100);
          return cursor == null
              ? SubscriberPage(all.take(100).toList(), nextCursor: '099')
              : SubscriberPage([all.last], nextCursor: null);
        },
        clock: () => time,
      );
      expect(await sync.refresh(), 101);
      expect(reads, 4);
      expect((await sync.readHistorical())?.subscribers.length, 101);
    },
  );

  test('changed second scan retains previous complete cache', () async {
    await cache.replace(
      account: fixture.owner,
      epoch: 1,
      capturedAt: time,
      subscribers: [sub('old')],
    );
    var reads = 0;
    final sync = SubscriberSnapshotSync(
      controller,
      cache,
      (_) async => {'authorized': true, 'epoch': 1},
      (_, _, _) async => SubscriberPage([
        sub('new', name: 'Version ${++reads}'),
      ], nextCursor: null),
      clock: () => time,
    );
    await expectLater(sync.refresh(), throwsStateError);
    final saved = await cache.read(
      account: fixture.owner,
      expectedEpoch: 1,
      now: time,
    );
    expect(saved?.subscribers.single.id, 'old');
  });

  test('stalled scan preserves cache and allows a fresh retry', () async {
    await cache.replace(
      account: fixture.owner,
      epoch: 1,
      capturedAt: time,
      subscribers: [sub('old')],
    );
    final pending = Completer<SubscriberPage>();
    var stalled = true;
    final sync = SubscriberSnapshotSync(
      controller,
      cache,
      (_) async => {'authorized': true, 'epoch': 1},
      (_, _, _) async => stalled
          ? pending.future
          : SubscriberPage([sub('fresh')], nextCursor: null),
      clock: () => time,
      readTimeout: const Duration(milliseconds: 50),
    );
    await expectLater(sync.refresh(), throwsA(isA<TimeoutException>()));
    final saved = await cache.read(
      account: fixture.owner,
      expectedEpoch: 1,
      now: time,
    );
    expect(saved?.subscribers.single.id, 'old');
    stalled = false;
    await controller.revalidate();
    expect(await sync.refresh(), 1);
    pending.complete(SubscriberPage([sub('late')], nextCursor: null));
    expect((await sync.readHistorical())?.subscribers.single.id, 'fresh');
  });

  test('reset during persistence purges obsolete snapshot', () async {
    var reads = 0;
    final sync = SubscriberSnapshotSync(
      controller,
      cache,
      (_) async => {'authorized': true, 'epoch': ++reads < 5 ? 1 : 2},
      (_, _, _) async => SubscriberPage([sub('s')], nextCursor: null),
      clock: () => time,
    );
    await expectLater(sync.refresh(), throwsStateError);
    expect(reads, 5);
    expect(db.select('SELECT * FROM subscriber_snapshot'), isEmpty);
  });

  test('reset cleanup preserves concurrently refreshed epoch', () async {
    var reads = 0;
    final otherCache = EncryptedSubscriberCache(
      db,
      storage.config('abcdefghijklmnopqrst'),
      SecretKey(List.filled(32, 7)),
    );
    final sync = SubscriberSnapshotSync(
      controller,
      cache,
      (_) async {
        if (++reads == 5) {
          await otherCache.replace(
            account: fixture.owner,
            epoch: 2,
            capturedAt: time,
            subscribers: [sub('new')],
          );
        }
        return {'authorized': true, 'epoch': reads < 5 ? 1 : 2};
      },
      (_, _, _) async => SubscriberPage([sub('old')], nextCursor: null),
      clock: () => time,
    );
    await expectLater(sync.refresh(), throwsStateError);
    final saved = await cache.read(
      account: fixture.owner,
      expectedEpoch: 2,
      now: time,
    );
    expect(saved?.subscribers.single.id, 'new');
  });

  test('backward cursor rejects scan and retains prior cache', () async {
    await cache.replace(
      account: fixture.owner,
      epoch: 1,
      capturedAt: time,
      subscribers: [sub('old')],
    );
    final rows = List.generate(100, (i) => sub(i.toString().padLeft(3, '0')));
    final sync = SubscriberSnapshotSync(
      controller,
      cache,
      (_) async => {'authorized': true, 'epoch': 1},
      (_, cursor, _) async => cursor == null
          ? SubscriberPage(rows, nextCursor: '099')
          : SubscriberPage([sub('000a')], nextCursor: null),
      clock: () => time,
    );
    await expectLater(sync.refresh(), throwsFormatException);
    final saved = await cache.read(
      account: fixture.owner,
      expectedEpoch: 1,
      now: time,
    );
    expect(saved?.subscribers.single.id, 'old');
  });

  test('repeated subscriber rejects scan and preserves cache', () async {
    await cache.replace(
      account: fixture.owner,
      epoch: 1,
      capturedAt: time,
      subscribers: [sub('old')],
    );
    final rows = List.generate(100, (i) => sub(i.toString().padLeft(3, '0')));
    final sync = SubscriberSnapshotSync(
      controller,
      cache,
      (_) async => {'authorized': true, 'epoch': 1},
      (_, cursor, _) async => cursor == null
          ? SubscriberPage(rows, nextCursor: '099')
          : SubscriberPage([rows.last], nextCursor: null),
      clock: () => time,
    );
    await expectLater(sync.refresh(), throwsFormatException);
    final saved = await cache.read(
      account: fixture.owner,
      expectedEpoch: 1,
      now: time,
    );
    expect(saved?.subscribers.single.id, 'old');
  });

  test(
    'epoch reset interrupts refresh without publishing partial pages',
    () async {
      var epochs = 0;
      final sync = SubscriberSnapshotSync(
        controller,
        cache,
        (_) async => {'authorized': true, 'epoch': ++epochs},
        (_, _, _) async => SubscriberPage([sub('s')], nextCursor: null),
        clock: () => time,
      );
      await expectLater(sync.refresh(), throwsStateError);
      expect(db.select('SELECT * FROM subscriber_snapshot'), isEmpty);
    },
  );
}
