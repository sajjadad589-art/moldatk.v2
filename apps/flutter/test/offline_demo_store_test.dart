import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/bootstrap/data/offline_demo_store.dart';

void main() {
  test('demo file persists collection and survives reopening', () async {
    final dir = await Directory.systemTemp.createTemp('molidatk-demo-test-');
    addTearDown(() => dir.delete(recursive: true));
    final store = OfflineDemoStore(dir);
    final ledger = await store.open();
    ledger.collect(85, 15000);
    ledger.rename(85, 'Demo name');
    final reopened = await store.open();
    expect(reopened.subscriber(85).paid, 15000);
    expect(reopened.subscriber(85).name, 'Demo name');
    expect(reopened.receipts.length, 1);
    reopened.reverse(1);
    expect((await store.open()).subscriber(85).paid, 0);
  });

  test('corrupt storage stays untouched when opening fails', () async {
    final dir = await Directory.systemTemp.createTemp('molidatk-demo-test-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/demo-journal-v1.json');
    await file.writeAsString('broken');
    await expectLater(OfflineDemoStore(dir).open(), throwsFormatException);
    expect(await file.readAsString(), 'broken');
  });
}
