import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/moldatk_theme.dart';
import '../../auth/presentation/legacy_login_screen.dart' show MoldatkMark;
import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../domain/offline_demo_ledger.dart';
import '../domain/offline_demo_preferences.dart';
import 'offline_connection_button.dart';

/// Synthetic receipt only. Never submitted to the financial printer endpoint.
class OfflineDemoReceipt extends StatelessWidget {
  const OfflineDemoReceipt({
    required this.receipt,
    this.template = const DemoReceiptTemplate(),
    super.key,
  });

  final DemoReceipt receipt;
  final DemoReceiptTemplate template;

  String get _heading => template.heading.isEmpty ? 'مولدتك' : template.heading;

  List<(String, String)> get _rows => [
    ('طريقة التسديد', receipt.method.label),
    ('رقم الإيصال', 'DEMO-${receipt.id}'),
    ('اسم المشترك وقت التسديد', receipt.subscriberName),
    ('رقم المشترك', '${receipt.subscriberId}'),
    if (template.showCollector && receipt.collectorName != null)
      ('الجابي', receipt.collectorName!),
    if (template.showCabin) ('الكابينة وقت التسديد', receipt.cabinName),
    ('شهر الإصدار', receipt.issuedMonth),
    ('الأمبيرات', '${receipt.amperes}'),
    if (template.showTariff) ...[
      ('سعر الأمبير', LegacyOwnerDashboard.money(receipt.invoiceRate)),
      if (receipt.fixedFee != 0)
        ('الرسم الثابت', LegacyOwnerDashboard.money(receipt.fixedFee)),
    ],
    ('قيمة الفاتورة', LegacyOwnerDashboard.money(receipt.charge)),
    ('الدين قبل التسديد', LegacyOwnerDashboard.money(receipt.debtBefore)),
    ('المبلغ المدفوع', LegacyOwnerDashboard.money(receipt.amount)),
    if (receipt.waivedAmount > 0)
      ('المبلغ المعفى', LegacyOwnerDashboard.money(receipt.waivedAmount)),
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
    appBar: AppBar(
      title: const Text('معاينة الإيصال'),
      actions: const [OfflineConnectionButton()],
    ),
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
                  Row(
                    children: [
                      const MoldatkMark(size: 34),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _heading,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const Icon(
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
                  if (template.footer.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(template.footer, textAlign: TextAlign.center),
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
                    _heading,
                    for (final (label, value) in _rows) '$label: $value',
                    if (template.footer.isNotEmpty) template.footer,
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
