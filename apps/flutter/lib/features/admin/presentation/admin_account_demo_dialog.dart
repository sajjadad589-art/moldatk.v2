import 'package:flutter/material.dart';

import '../domain/admin_account_preview.dart';
import '../domain/admin_generator_summary.dart';
import '../domain/admin_renewal_preview.dart';
import '../domain/platform_admin_account.dart';

enum AdminDemoAction { create, email, suspend, resume }

class AdminAccountDemoDialog extends StatefulWidget {
  const AdminAccountDemoDialog({
    required this.account,
    required this.action,
    this.generator,
    super.key,
  });

  final PlatformAdminAccount account;
  final AdminDemoAction action;
  final AdminGeneratorSummary? generator;

  @override
  State<AdminAccountDemoDialog> createState() => _AdminAccountDemoDialogState();
}

class _AdminAccountDemoDialogState extends State<AdminAccountDemoDialog> {
  final _name = TextEditingController(text: 'مولدة افتراضية');
  final _owner = TextEditingController(text: 'مالك افتراضي');
  final _email = TextEditingController(text: 'demo@example.invalid');
  final _reason = TextEditingController(text: 'تقييد تجريبي');
  bool _valid = false;
  bool _error = false;

  @override
  void dispose() {
    _name.dispose();
    _owner.dispose();
    _email.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _check() {
    try {
      final id = widget.generator?.id ?? '';
      switch (widget.action) {
        case AdminDemoAction.create:
          AdminAccountPreview.create(
            account: widget.account,
            name: _name.text,
            owner: _owner.text,
            email: _email.text,
            plan: const AdminSubscriptionPlan(
              id: 'demo',
              name: 'شهري تجريبي',
              price: 30000,
              active: true,
              custom: false,
              days: 30,
            ),
            startsAt: DateTime.now().toUtc(),
            price: 30000,
          );
        case AdminDemoAction.email:
          AdminAccountPreview.emailChange(
            account: widget.account,
            generatorId: id,
            email: _email.text,
          );
        case AdminDemoAction.suspend:
        case AdminDemoAction.resume:
          AdminAccountPreview.statusChange(
            account: widget.account,
            generatorId: id,
            suspended: widget.action == AdminDemoAction.suspend,
            reason: _reason.text,
          );
      }
      setState(() {
        _valid = true;
        _error = false;
      });
    } catch (_) {
      setState(() {
        _valid = false;
        _error = true;
      });
    }
  }

  Widget _field(TextEditingController controller, String label) => TextField(
    controller: controller,
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => setState(() {
      _valid = false;
      _error = false;
    }),
  );

  @override
  Widget build(BuildContext context) {
    final action = widget.action;
    return AlertDialog(
      title: Text(switch (action) {
        AdminDemoAction.create => 'معاينة إنشاء حساب',
        AdminDemoAction.email => 'معاينة تعديل البريد',
        AdminDemoAction.suspend => 'معاينة إيقاف الحساب',
        AdminDemoAction.resume => 'معاينة رفع التقييد',
      }),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('بيانات وهمية فقط — لا تدخل بيانات دخول حقيقية.'),
            if (widget.generator != null) Text(widget.generator!.name),
            if (action == AdminDemoAction.create) ...[
              _field(_name, 'اسم المولدة'),
              _field(_owner, 'اسم المالك'),
              const Text('باقة افتراضية: 30 يوم — 30000 د.ع'),
            ],
            if (action == AdminDemoAction.create ||
                action == AdminDemoAction.email)
              _field(_email, 'البريد الإلكتروني'),
            if (action == AdminDemoAction.suspend)
              _field(_reason, 'سبب الإيقاف'),
            if (action == AdminDemoAction.resume)
              const Text('رفع التقييد لا يعني تجديد الاشتراك المنتهي.'),
            OutlinedButton(
              onPressed: _check,
              child: const Text('التحقق من الطلب'),
            ),
            if (_error) const Text('البيانات أو الصلاحية غير صالحة.'),
            if (_valid)
              const Text('المعاينة صالحة محلياً — لم يُرسل أي طلب للخادم.'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}
