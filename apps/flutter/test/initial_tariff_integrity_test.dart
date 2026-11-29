import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/settings/domain/initial_tariff_command.dart';

import 'initial_tariff_command_test.dart' as initial;
import 'payment_command_test.dart' as fixture;

void main() {
  test('initial tariff receipt rejects stale epoch and altered request', () {
    final command = initial.command();
    final receipt = initial.receipt(command);
    for (final change in <Map<String, Object?>>[
      {'epoch': command.epoch + 1},
      {'requestId': 'different-request'},
      {'month': '2026-11'},
      {'generatorId': 'different-generator'},
      {
        'prices': {'normal': 1, 'commercial': 15000, 'golden': 20000},
      },
    ]) {
      expect(
        () => command.verifyReceipt(fixture.owner, {...receipt, ...change}),
        throwsFormatException,
      );
    }
  });

  test('initial tariff receipt rejects a charged free tier', () {
    final command = initial.command();
    final receipt = initial.receipt(command);
    final tiers = (receipt['tiers'] as List)
        .map((row) => Map<String, Object?>.from(row as Map))
        .toList();
    tiers.singleWhere((row) => row['type'] == 'free')['pricePerAmpere'] = 1;
    expect(
      () => command.verifyReceipt(fixture.owner, {...receipt, 'tiers': tiers}),
      throwsFormatException,
    );
  });

  test(
    'initial tariff recovery rejects cross-generator and negative epoch',
    () {
      final command = initial.command();
      for (final change in <Map<String, Object?>>[
        {'generatorId': 'different-generator'},
        {'actorId': 'different-actor'},
        {'epoch': -1},
      ]) {
        expect(
          () => InitialTariffCommand.restore({
            ...command.toRecoveryJson(),
            ...change,
          }, account: fixture.owner),
          throwsFormatException,
        );
      }
    },
  );
}
