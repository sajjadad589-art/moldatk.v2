import 'package:flutter/material.dart';

import '../domain/admin_demo_data.dart';
import '../domain/admin_generator_summary.dart';
import 'admin_generator_list.dart';

/// Synthetic development preview. No API, token, or production mutation.
class AdminDemoScreen extends StatefulWidget {
  const AdminDemoScreen({super.key});

  @override
  State<AdminDemoScreen> createState() => _AdminDemoScreenState();
}

class _AdminDemoScreenState extends State<AdminDemoScreen> {
  bool _owner = true;
  bool _activate = false;
  bool _edit = false;
  bool _create = false;
  int _selected = 0;

  Widget _metric(String label, String value) => Card(
    child: ListTile(
      title: Text(label),
      trailing: Text(
        value,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    ),
  );

  Widget _permissions() => Column(
    children: [
      const Text('محاكاة صلاحيات المدير المحدود — لا تعديل لحساب فعلي'),
      SwitchListTile(
        title: const Text('تجديد وإيقاف الحسابات'),
        value: _activate,
        onChanged: (v) => setState(() => _activate = v),
      ),
      SwitchListTile(
        title: const Text('تعديل الحسابات'),
        value: _edit,
        onChanged: (v) => setState(() => _edit = v),
      ),
      SwitchListTile(
        title: const Text('إنشاء حساب صاحب مولدة'),
        value: _create,
        onChanged: (v) => setState(() => _create = v),
      ),
    ],
  );

  Widget _panel(int selected) => switch (selected) {
    0 => Column(
      children: [
        _metric('إجمالي أصحاب المولدات', '${AdminDemoData.generators.length}'),
        _metric('إجمالي المشتركين', '${AdminDemoData.totalSubscribers}'),
        _metric(
          'الحسابات الفعالة',
          '${AdminDemoData.count(AdminGeneratorStatus.active)}',
        ),
        _metric('تنتهي خلال 7 أيام', '${AdminDemoData.endingSoon}'),
        _metric('تاريخ بيانات المثال', '2026-12-01'),
      ],
    ),
    2 => Column(
      children: [
        _metric(
          'الحسابات الفعالة',
          '${AdminDemoData.count(AdminGeneratorStatus.active)}',
        ),
        _metric(
          'الحسابات المنتهية',
          '${AdminDemoData.count(AdminGeneratorStatus.expired)}',
        ),
        _metric(
          'الحسابات الموقوفة',
          '${AdminDemoData.count(AdminGeneratorStatus.suspended)}',
        ),
        const Card(
          child: ListTile(
            title: Text('إيرادات الاشتراكات'),
            subtitle: Text('لا يوجد سجل تحصيل لمنصة الإنتاج في هذه المحاكاة.'),
          ),
        ),
      ],
    ),
    3 => const Card(
      child: ListTile(
        leading: Icon(Icons.inbox_outlined),
        title: Text('طلبات الموقع'),
        subtitle: Text('لا توجد طلبات تجريبية. الاتصال بالموقع غير مفعّل.'),
      ),
    ),
    4 => const Card(
      child: ListTile(
        leading: Icon(Icons.notifications_none),
        title: Text('الإشعارات'),
        subtitle: Text('لا توجد إشعارات منشورة في المعاينة.'),
      ),
    ),
    5 => const Card(
      child: ListTile(
        leading: Icon(Icons.info_outline),
        title: Text('الموقع والتحديثات'),
        subtitle: Text('إصدار تطوير محلي. النشر والتحديث الفعلي معطلان.'),
      ),
    ),
    6 => _permissions(),
    _ => const SizedBox.shrink(),
  };

  @override
  Widget build(BuildContext context) {
    final account = AdminDemoData.account(
      owner: _owner,
      canActivate: _activate,
      canEdit: _edit,
      canCreateGenerator: _create,
    );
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
            if (_selected == 1)
              AdminGeneratorList(
                account: account,
                demoRenewalEnabled: true,
                generators: AdminDemoData.generators,
              )
            else
              _panel(_selected),
          ],
        ),
      ),
    );
  }
}
