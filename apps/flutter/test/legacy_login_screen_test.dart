import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/data/secure_session_store.dart';
import 'package:moldatk_flutter/features/auth/domain/operator_account.dart';
import 'package:moldatk_flutter/features/auth/presentation/legacy_login_screen.dart';

class MemoryStorage implements SecretStorage {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

OperatorAccount owner() => OperatorAccount.fromJson({
  'userId': 'owner-1',
  'generatorId': 'generator-1',
  'generatorName': 'مولدة الاختبار',
  'role': 'generator_admin',
});

void main() {
  test('remembered cards store only display metadata', () async {
    final storage = MemoryStorage();
    final store = RememberedLoginStore('test.invalid', storage);
    await store.remember('owner@example.test', owner());
    await store.remember('OWNER@example.test', owner());
    final cards = await store.load();
    expect(cards, hasLength(1));
    expect(cards.single.name, 'مولدة الاختبار');
    final raw = jsonDecode(storage.values[store.key]!);
    expect((raw as List).single, {
      'identifier': 'OWNER@example.test',
      'name': 'مولدة الاختبار',
      'role': 'صاحب المولدة',
    });
    final other = RememberedLoginStore('other.invalid', storage);
    expect(await other.load(), isEmpty);
  });

  testWidgets('saved card requires a secret and submits to real callback', (
    tester,
  ) async {
    final storage = MemoryStorage();
    final store = RememberedLoginStore('test.invalid', storage);
    await store.remember('owner@example.test', owner());
    final submissions = <List<String>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LegacyLoginScreen(
          store: store,
          busy: false,
          onSubmit: (identifier, secret) async {
            submissions.add([identifier, secret]);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('اختر حسابك'), findsOneWidget);
    expect(submissions, isEmpty);
    await tester.tap(find.text('مولدة الاختبار'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'test-password');
    final submit = find.widgetWithText(FilledButton, 'تسجيل الدخول');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(submissions, [
      ['owner@example.test', 'test-password'],
    ]);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
    expect(storage.values.values.join(), isNot(contains('test-password')));
  });
}
