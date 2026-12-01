import 'package:flutter/material.dart';

import '../../../app/moldatk_theme.dart';

/// Matches the legacy monitor, which has no connected telemetry or controls.
class LegacyGeneratorMonitor extends StatelessWidget {
  const LegacyGeneratorMonitor({super.key});

  static const _items = <(String, IconData)>[
    ('خزان الوقود', Icons.local_gas_station_outlined),
    ('الحمل والفولتية', Icons.bolt_outlined),
    ('صيانة الزيت والفلاتر', Icons.build_outlined),
    ('سجل تفريغ الكاز', Icons.receipt_long_outlined),
    ('ساعات التشغيل', Icons.schedule_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = dark ? MoldatkTheme.darkMonitorSurface : Colors.white;
    final amber = dark ? MoldatkTheme.gold : MoldatkTheme.lightMonitorAccent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.speed, color: amber),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'مراقبة الحالة التشغيلية',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                    _soon(amber),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('سيتم ربط بيانات المولد الفعلية لاحقاً.'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (final (label, icon) in _items)
          Card(
            color: surface,
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: amber.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: amber),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  _soon(amber),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _soon(Color amber) => Text(
    'قريباً',
    style: TextStyle(color: amber, fontWeight: FontWeight.bold, fontSize: 12),
  );
}
