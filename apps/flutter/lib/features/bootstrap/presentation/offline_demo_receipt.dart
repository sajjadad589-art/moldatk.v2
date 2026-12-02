import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/moldatk_theme.dart';
import '../../auth/presentation/legacy_login_screen.dart' show MoldatkMark;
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
    if (receipt.collectorName != null) ('الجابي', receipt.collectorName!),
    ('الكابينة وقت التسديد', receipt.cabinName),
    ('شهر الإصدار', receipt.issuedMonth),
    ('الأمبيرات', '${receipt.amperes}'),
    ('سعر الأمبير', LegacyOwnerDashboard.money(receipt.invoiceRate)),
    if (receipt.fixedFee != 0)
      ('الرسم الثابت', LegacyOwnerDashboard.money(receipt.fixedFee)),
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
                  const Row(
                    children: [
                      MoldatkMark(size: 34),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'مولدتك',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.receipt_long_outlined,
                        color: MoldatkTheme.blue,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 8,
                    ),
                    decoration: BoxDecoration(
                      color: MoldatkTheme.gold.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      warning,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final (label, value) in _rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              label,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              value,
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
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
