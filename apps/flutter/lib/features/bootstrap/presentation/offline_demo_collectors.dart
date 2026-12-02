import 'package:flutter/material.dart';

import '../domain/offline_demo_ledger.dart';

class OfflineDemoCollectors extends StatelessWidget {
  const OfflineDemoCollectors({
    required this.ledger,
    required this.onChanged,
    required this.onOpen,
    super.key,
  });

  final OfflineDemoLedger ledger;
  final VoidCallback onChanged;
  final ValueChanged<DemoCollector> onOpen;

  static const _labels = {
    DemoCollectorPermission.collect: 'قبض الاشتراكات',
    DemoCollectorPermission.cancel: 'إلغاء التسديد',
    DemoCollectorPermission.add: 'إضافة مشترك',
    DemoCollectorPermission.edit: 'تعديل الاسم والهاتف',
    DemoCollectorPermission.exempt: 'منح الإعفاء',
    DemoCollectorPermission.receipts: 'عرض ونسخ الإيصالات',
    DemoCollectorPermission.reports: 'تقارير الكابينات المسندة',
  };

  Future<void> _edit(BuildContext context, DemoCollector? collector) async {
    final form = GlobalKey<FormState>();
    var name = collector?.name ?? '';
    var active = collector?.active ?? true;
    final cabins = <int>{...?collector?.cabins};
    final permissions = <DemoCollectorPermission>{...?collector?.permissions};
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(
            collector == null ? 'إضافة جابي تجريبي' : 'صلاحيات الجابي',
          ),
          scrollable: true,
          content: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  initialValue: name,
                  onChanged: (value) => name = value,
                  validator: (_) =>
                      name.trim().isEmpty || name.trim().length > 60
                      ? 'أدخل اسماً لا يتجاوز ٦٠ حرفاً'
                      : null,
                  decoration: const InputDecoration(labelText: 'اسم الجابي'),
                ),
                SwitchListTile(
                  title: const Text('حساب نشط'),
                  value: active,
                  onChanged: (value) => update(() => active = value),
                ),
                const Text('الكابينات المسندة'),
                for (final cabin in ledger.cabins)
                  CheckboxListTile(
                    dense: true,
                    title: Text(cabin.name),
                    value: cabins.contains(cabin.id),
                    onChanged: (enabled) => update(() {
                      if (enabled == true) {
                        cabins.add(cabin.id);
                      } else {
                        cabins.remove(cabin.id);
                      }
                    }),
                  ),
                const Text('الصلاحيات'),
                for (final permission in _labels.entries)
                  CheckboxListTile(
                    dense: true,
                    title: Text(permission.value),
                    value: permissions.contains(permission.key),
                    onChanged: (enabled) => update(() {
                      if (enabled == true) {
                        permissions.add(permission.key);
                      } else {
                        permissions.remove(permission.key);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: cabins.isEmpty
                  ? null
                  : () {
                      if (form.currentState!.validate()) {
                        Navigator.pop(context, true);
                      }
                    },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    try {
      ledger.saveCollector(
        id: collector?.id,
        name: name,
        cabins: cabins,
        permissions: permissions,
        active: active,
      );
      onChanged();
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر حفظ الجابي. تحقق من الاسم والكابينات.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FilledButton.icon(
        icon: const Icon(Icons.person_add_alt),
        onPressed: () => _edit(context, null),
        label: const Text('إضافة جابي'),
      ),
      if (ledger.collectors.isEmpty)
        const ListTile(
          leading: Icon(Icons.badge_outlined),
          title: Text('ماكو جباة مضافين لحد الآن.'),
        ),
      for (final collector in ledger.collectors)
        Card(
          child: ListTile(
            title: Text(collector.name),
            subtitle: Text(
              collector.active
                  ? collector.cabins
                        .map((id) => ledger.cabin(id).name)
                        .join('، ')
                  : 'موقوف',
            ),
            onTap: collector.active ? () => onOpen(collector) : null,
            trailing: IconButton(
              tooltip: 'تعديل صلاحيات الجابي',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _edit(context, collector),
            ),
          ),
        ),
    ],
  );
}
