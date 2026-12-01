import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/admin/domain/admin_demo_data.dart';
import 'package:moldatk_flutter/features/admin/domain/admin_generator_summary.dart';

void main() {
  test('administrative fixture totals reconcile with visible accounts', () {
    expect(AdminDemoData.generators.length, 3);
    expect(AdminDemoData.totalSubscribers, 665);
    expect(AdminDemoData.count(AdminGeneratorStatus.active), 1);
    expect(AdminDemoData.count(AdminGeneratorStatus.expired), 1);
    expect(AdminDemoData.count(AdminGeneratorStatus.suspended), 1);
    expect(AdminDemoData.endingSoon, 1);
  });

  test('demo manager permissions are independent and default denied', () {
    final denied = AdminDemoData.account(owner: false);
    expect(denied.isOwner, isFalse);
    expect(denied.canActivate, isFalse);
    expect(denied.canEdit, isFalse);
    expect(denied.canCreateGenerator, isFalse);
    final limited = AdminDemoData.account(owner: false, canEdit: true);
    expect(limited.isOwner, isFalse);
    expect(limited.canEdit, isTrue);
    expect(limited.canActivate, isFalse);
    expect(limited.canCreateGenerator, isFalse);
    final owner = AdminDemoData.account(owner: true);
    expect(owner.isOwner, isTrue);
    expect(
      owner.canActivate && owner.canEdit && owner.canCreateGenerator,
      isTrue,
    );
  });
}
