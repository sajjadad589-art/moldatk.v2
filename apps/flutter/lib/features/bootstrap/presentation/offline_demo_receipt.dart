import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../domain/offline_demo_ledger.dart';

/// Synthetic receipt only. Never submitted to the financial printer endpoint.
class OfflineDemoReceipt extends StatelessWidget {
  const OfflineDemoReceipt({required this.receipt, super.key});

  final DemoReceipt receipt;

  List<(String, String)> get _rows => [
    ('رقم الإيصال', 'DEMO-${receipt.id}'),
    ('اسم المشترك وقت التسديد', receipt.subscriberName),
    ('رقم المشترك', '${receipt.subscriberId}'),
    ('الكابينة وقت التسديد', receipt.cabinName),
    ('شهر الإصدار', receipt.issuedMonth),
    ('الأمبيرات', '${receipt.amperes}'),
    ('سعر الأمبير', LegacyOwnerDashboard.money(receipt.invoiceRate)),
    ('قيمة الفاتورة', LegacyOwnerDashboard.money(receipt.charge)),
    ('الدين قبل التسديد', LegacyOwnerDashboard.money(receipt.debtBefore)),
    ('المبلغ المدفوع', LegacyOwnerDashboard.money(receipt.amount)),
    (
      'الدين بعد التسديد وقت الإصدار',
      LegacyOwnerDashboard.money(receipt.debtAfter),
    ),
    for (final a in receipt.allocations)
      ('تسديد شهر ${a.month}', LegacyOwnerDashboard.money(a.amount)),
    ('الحالة', receipt.reversed ? 'ملغى' : 'تجريبي'),
  ];

  static const warning = 'إيصال تجريبي — غير صالح للتحصيل الفعلي';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('معاينة الإيصال')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'مولدتك',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const Text(warning, textAlign: TextAlign.center),
                  const Divider(),
                  for (final (label, value) in _rows)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(label),
                      subtitle: Text(value),
                    ),
                ],
              ),
            ),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(
                  text: [
                    warning,
                    for (final (label, value) in _rows) '$label: $value',
                  ].join('\n'),
                ),
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم نسخ الإيصال التجريبي')),
              );
            },
            icon: const Icon(Icons.copy),
            label: const Text('نسخ الإيصال التجريبي'),
          ),
          const Text('الطباعة الفعلية تحتاج فحص جهاز SUNMI من الإعدادات.'),
        ],
      ),
    ),
  );
}
