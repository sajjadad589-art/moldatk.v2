import 'package:flutter/material.dart';

import '../domain/platform_admin_account.dart';

/// Synthetic development preview. No API, token, or mutation is available.
class AdminDemoScreen extends StatefulWidget {
  const AdminDemoScreen({super.key});

  @override
  State<AdminDemoScreen> createState() => _AdminDemoScreenState();
}

class _AdminDemoScreenState extends State<AdminDemoScreen> {
  bool _owner = true;
  int _selected = 0;

  PlatformAdminAccount get _fixture =>
      PlatformAdminAccount.fromVerifiedResponses(
        authenticatedUserId: 'demo',
        account: {
          'userId': 'demo',
          'generatorId': '',
          'ownerName': 'إدارة تجريبية',
          'role': _owner ? 'super_admin' : 'super_admin_manager',
        },
        managerResponse: {
          'ok': true,
          'is_owner': _owner,
          'managers': [
            if (!_owner)
              {
                'id': 'demo',
                'is_active': true,
                'is_owner': false,
                'can_activate': false,
                'can_edit': false,
                'can_create_generator': false,
              },
          ],
        },
      );

  @override
  Widget build(BuildContext context) {
    final account = _fixture;
    final tabs = [
      ('الرئيسية', Icons.dashboard_outlined),
      ('أصحاب المولدات', Icons.people_outline),
      ('الحسابات', Icons.account_balance_wallet_outlined),
      ('طلبات الموقع', Icons.receipt_long_outlined),
      if (account.isOwner) ...[
        ('الإشعارات', Icons.notifications_outlined),
        ('الموقع والتحديثات', Icons.build_outlined),
        ('مدراء السوبر أدمن', Icons.admin_panel_settings_outlined),
      ],
    ];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1530),
        foregroundColor: Colors.white,
        title: const Text('molidatk — Super Admin'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('معاينة تطوير — بيانات وهمية فقط'),
            SwitchListTile(
              title: Text(_owner ? 'السوبر أدمن الرئيسي' : 'مدير محدود'),
              value: _owner,
              onChanged: (value) => setState(() {
                _owner = value;
                _selected = 0;
              }),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < tabs.length; i++)
                  ChoiceChip(
                    avatar: Icon(tabs[i].$2, size: 18),
                    label: Text(tabs[i].$1),
                    selected: i == _selected,
                    onSelected: (_) => setState(() => _selected = i),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_selected == 0)
              for (final (label, value) in const [
                ('إجمالي أصحاب المولدات', '12'),
                ('إجمالي المشتركين', '1,240'),
                ('الحسابات الفعالة', '9'),
                ('تنتهي خلال 7 أيام', '2'),
                ('إيراد هذا الشهر', '450,000 د.ع'),
                ('إجمالي المستحصل', '1,200,000 د.ع'),
                ('إيراد السنة', '1,200,000 د.ع'),
                ('إشعارات منشورة', '3'),
              ])
                Card(
                  child: ListTile(
                    title: Text(label),
                    trailing: Text(
                      value,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                )
            else if (_selected == 1) ...[
              const Text('حسابات افتراضية — لا يمكن تعديلها'),
              for (final (name, state) in const [
                ('مولدة تجريبية 1', 'فعال'),
                ('مولدة تجريبية 2', 'منتهي'),
                ('مولدة تجريبية 3', 'موقوف'),
              ])
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.business_outlined),
                    title: Text(name),
                    subtitle: Text(state),
                  ),
                ),
              Text('صلاحية التفعيل: ${account.canActivate ? 'نعم' : 'لا'}'),
              Text('صلاحية التعديل: ${account.canEdit ? 'نعم' : 'لا'}'),
              Text('صلاحية الإنشاء: ${account.canCreateGenerator ? 'نعم' : 'لا'}'),
            ] else
              Card(
                child: ListTile(
                  title: Text(tabs[_selected].$1),
                  subtitle: const Text('الربط بالخادم غير مفعّل في المعاينة.'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
