import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/collector_scope.dart';
import 'package:moldatk_flutter/features/auth/domain/operator_account.dart';

final collector = OperatorAccount.fromJson({
  'userId': 'c',
  'generatorId': 'g',
  'generatorName': 'Fixture',
  'role': 'collector',
});

Map<String, Object?> row() => {
  'id': 'c',
  'generator_id': 'g',
  'is_active': true,
  'assigned_all_lines': false,
  'assigned_line_id': 'a',
  'assigned_line_ids': ['a', 'b'],
  'permissions': {'canCollectPayments': true},
};

void main() {
  test('collector scope uses IDs and explicit permissions only', () {
    final scope = CollectorScope.fromRow(collector, row());
    expect(scope.allowsLine('a'), isTrue);
    expect(scope.allowsLine('b'), isTrue);
    expect(scope.allowsLine('foreign'), isFalse);
    expect(scope.allowsLine(null), isFalse);
    expect(scope.canCollect, isTrue);
    expect(scope.canPrint, isFalse);
  });

  test('inactive, foreign or contradictory roster is rejected', () {
    for (final change in [
      {'is_active': false},
      {'generator_id': 'foreign'},
      {'id': 'other'},
      {'assigned_all_lines': 'true'},
      {'assigned_line_id': 'foreign'},
    ]) {
      expect(
        () => CollectorScope.fromRow(collector, {...row(), ...change}),
        throwsFormatException,
      );
    }
  });

  test('assignment and permission changes invalidate the scope', () {
    final initial = CollectorScope.fromRow(collector, row());
    final changed = CollectorScope.fromRow(collector, {
      ...row(),
      'assigned_line_ids': ['a'],
    });
    final revoked = CollectorScope.fromRow(collector, {
      ...row(),
      'permissions': {'canCollectPayments': false},
    });
    expect(changed.fingerprint, isNot(initial.fingerprint));
    expect(revoked.fingerprint, isNot(initial.fingerprint));
    expect(revoked.canCollect, isFalse);
  });
}
