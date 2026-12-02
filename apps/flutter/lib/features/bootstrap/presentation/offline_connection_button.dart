import 'package:flutter/material.dart';

import '../../../app/moldatk_dialog.dart';
import '../../../app/moldatk_theme.dart';

/// The installed preview uses a local ledger and has no sync service.
class OfflineConnectionButton extends StatelessWidget {
  const OfflineConnectionButton({super.key});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'حالة الاتصال',
    excludeFromSemantics: true,
    child: TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: MoldatkTheme.gold,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      icon: const Icon(Icons.cloud_off_outlined, size: 19),
      label: const Text(
        'محلي',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
      ),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => MoldatkDialog(
          title: const Text('حالة الاتصال'),
          icon: Icons.cloud_off_outlined,
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text('الوضع المحلي'),
                subtitle: Text('تبقى بيانات هذه النسخة على الجهاز.'),
              ),
              ListTile(
                title: Text('آخر مزامنة ناجحة'),
                subtitle: Text(
                  'المزامنة مع السيرفر غير مفعّلة في النسخة التجريبية.',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    ),
  );
}
