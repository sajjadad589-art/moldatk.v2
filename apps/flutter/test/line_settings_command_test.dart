import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/settings/domain/line_settings_command.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_draft.dart';

import 'payment_command_test.dart' as fixture;

SubscriberDraftContext options({String actor = 'owner'}) =>
    SubscriberDraftContext(
      currentMonth: '2026-11',
      actorId: actor,
      generatorId: 'g',
      syncEpoch: 1,
      hasPricing: true,
      canAdd: true,
      canApplyFree: true,
      tiers: const [],
      history: const [],
      lines: const [
        SubscriberLineOption(
          'line-a',
          'Line A',
          metadata: LineMetadata(
            zone: 'Zone',
            technician: 'Tech',
            capacity: 100,
            load: 90,
            subscribers: 10,
            updatedAt: '2026-11-29T00:00:00Z',
          ),
        ),
      ],
    );

LineSettingsCommand prepare({
  String? id,
  String name = 'Line B',
  int capacity = 120,
  String actor = 'owner',
}) => LineSettingsCommand.prepare(
  account: fixture.owner,
  options: options(actor: actor),
  lineId: id,
  name: name,
  zone: 'Zone 2',
  technician: 'Tech 2',
  capacity: capacity,
);

void main() {
  test('create checks original scope and exact receipt metadata', () {
    final command = prepare();
    final response = {
      'ok': true,
      'generatorId': 'g',
      'requestId': command.payload['requestId'],
      'lineId': 'flutter-line-${command.payload['requestId']}',
      'name': 'Line B',
      'zone': 'Zone 2',
      'technician': 'Tech 2',
      'capacity': 120,
      'updatedAt': '2026-11-29T01:00:00Z',
      'replayed': false,
    };
    expect(command.verifyReceipt(response), isFalse);
    expect(
      () => command.verifyReceipt({...response, 'capacity': 1}),
      throwsFormatException,
    );
    expect(() => prepare(actor: 'foreign'), throwsFormatException);
    expect(() => prepare(name: 'Line A'), throwsFormatException);
  });

  test('edit rejects rename and reducing capacity below load', () {
    final command = prepare(id: 'line-a', name: 'Line A');
    expect(command.payload['expectedUpdatedAt'], '2026-11-29T00:00:00Z');
    expect(() => prepare(id: 'line-a'), throwsFormatException);
    expect(
      () => prepare(id: 'line-a', name: 'Line A', capacity: 89),
      throwsFormatException,
    );
    expect(() => prepare(id: 'foreign'), throwsFormatException);
  });
}
