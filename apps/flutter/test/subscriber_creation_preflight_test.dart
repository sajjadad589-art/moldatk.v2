import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/session_controller.dart';
import 'package:moldatk_flutter/features/auth/presentation/staging_session_screen.dart';

import 'session_controller_test.dart' show FakeGateway, fixture, login;

void main() {
  test(
    'a pending operation blocks addition without locking the owner',
    () async {
      final session = SessionController(FakeGateway());
      addTearDown(session.dispose);
      await login(session);
      var checkedAfterBlocker = false;
      expect(
        await hasBlockingSubscriberCreationOperation(session, [
          (account) async {
            expect(account.userId, fixture.userId);
            return null;
          },
          (_) async => Object(),
          (_) async {
            checkedAfterBlocker = true;
            return null;
          },
        ]),
        isTrue,
      );
      expect(checkedAfterBlocker, isFalse);
      expect(session.phase, SessionPhase.active);
      expect(session.account?.generatorId, fixture.generatorId);
      expect(
        await hasBlockingSubscriberCreationOperation(session, [
          (_) async => null,
          (_) async => null,
        ]),
        isFalse,
      );
    },
  );

  test('a genuine preflight error still invalidates authorization', () async {
    final session = SessionController(FakeGateway());
    addTearDown(session.dispose);
    await login(session);
    await expectLater(
      hasBlockingSubscriberCreationOperation(session, [
        (_) async => throw StateError('fixture store unavailable'),
      ]),
      throwsStateError,
    );
    expect(session.phase, SessionPhase.unavailable);
    expect(session.account, isNull);
  });
}
