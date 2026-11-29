import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/cashbox/data/cashbox_reader.dart';
import 'package:moldatk_flutter/features/cashbox/domain/cashbox_snapshot.dart';

import 'payment_command_test.dart' as fixture;

void main() {
  final owner = fixture.owner;
  final now = DateTime.utc(2026, 11, 29);

  test('cashbox before first reset is authoritative, including zero', () async {
    final reader = CashboxReader(
      (_) async => {'authorized': true, 'epoch': 1},
      (_) async => {'reset_id': null, 'reset_at': null, 'balance': 45000},
    );
    final result = await reader.read(owner);
    expect(result.balance, 45000);
    expect(result.resetAt, isNull);
    expect(result.epoch, 1);
  });

  test('reset marker requires paired UUID and zoned timestamp', () {
    final value = CashboxSnapshot.decode(
      account: owner,
      epoch: 1,
      response: {
        'reset_id': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        'reset_at': '2026-11-29T00:00:00Z',
        'balance': 0,
      },
      observedAt: now,
    );
    expect(value.balance, 0);
    expect(value.resetAt, now);
    for (final invalid in [
      {'reset_id': null, 'reset_at': null, 'balance': -1},
      {'reset_id': null, 'reset_at': null, 'balance': '45000'},
      {'reset_id': 'bad', 'reset_at': null, 'balance': 0},
      {'reset_id': null, 'reset_at': null},
    ]) {
      expect(
        () => CashboxSnapshot.decode(
          account: owner,
          epoch: 1,
          response: invalid,
          observedAt: now,
        ),
        throwsFormatException,
      );
    }
  });

  test('changed reset epoch refuses the observed balance', () async {
    var epoch = 0;
    final reader = CashboxReader(
      (_) async => {'authorized': true, 'epoch': ++epoch},
      (_) async => {'reset_id': null, 'reset_at': null, 'balance': 45000},
    );
    await expectLater(reader.read(owner), throwsStateError);
  });
}
