import 'package:flutter/material.dart';

import '../domain/platform_admin_account.dart';
import '../domain/admin_generator_summary.dart';
import 'admin_generator_list.dart';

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
            else if (_selected == 1)
              AdminGeneratorList(
                account: account,
                demoRenewalEnabled: true,
                generators: [
                  for (final (id, name, area, state, count) in const [
                    (
                      'g1',
                      'مولدة تجريبية 1',
                      'المنطقة الأولى',
                      AdminGeneratorStatus.active,
                      420,
                    ),
                    (
                      'g2',
                      'مولدة تجريبية 2',
                      'المنطقة الثانية',
                      AdminGeneratorStatus.expired,
                      160,
                    ),
                    (
                      'g3',
                      'مولدة تجريبية 3',
                      'المنطقة الثالثة',
                      AdminGeneratorStatus.suspended,
                      85,
                    ),
                  ])
                    AdminGeneratorSummary(
                      id: id,
                      name: name,
                      owner: 'صاحب حساب افتراضي',
                      area: area,
                      phone: '—',
                      subscribers: count,
                      status: state,
                      endsAt: DateTime.utc(2026, 12, 15),
                    ),
                ],
              )
            else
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
