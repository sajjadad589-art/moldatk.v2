import 'package:flutter/material.dart';

import '../../subscribers/domain/subscriber_draft.dart';

/// Historical observation of the verified options, not a tariff editor.
class GeneratorSettingsOverview extends StatelessWidget {
  const GeneratorSettingsOverview({
    required this.options,
    this.onEditLine,
    this.enabled = true,
    super.key,
  });

  final ValueChanged<SubscriberLineOption?>? onEditLine;
  final bool enabled;

  final SubscriberDraftContext options;

  @override
  Widget build(BuildContext context) {
    final prices = options.history
        .where((item) => item.tariff.monthId == options.currentMonth)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('التسعيرة الحالية', style: Theme.of(context).textTheme.titleLarge),
        if (!options.hasPricing)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('لا توجد تسعيرة نشطة معتمدة.'),
            ),
          )
        else ...[
          Text('الشهر: ${options.currentMonth}'),
          for (final tier in options.tiers)
            Builder(
              builder: (context) {
                final matches = prices.where((p) => p.tierId == tier.id);
                if (matches.length != 1) {
                  return const ListTile(
                    title: Text('تعذر مطابقة إحدى التسعيرات.'),
                  );
                }
                final tariff = matches.single.tariff;
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.bolt_outlined),
                    title: Text(tier.name),
                    subtitle: Text(
                      'سعر الأمبير: ${tariff.pricePerAmpere} د.ع\n'
                      'الرسم الثابت: ${tariff.fixedFee} د.ع',
                    ),
                  ),
                );
              },
            ),
        ],
        const SizedBox(height: 20),
        Text(
          'الكابينات المسجلة (${options.lines.length})',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (onEditLine != null)
          OutlinedButton.icon(
            onPressed: enabled ? () => onEditLine!(null) : null,
            icon: const Icon(Icons.add),
            label: const Text('إضافة كابينة'),
          ),
        if (options.lines.isEmpty)
          const Text('لا توجد كابينات مسجلة.')
        else
          for (final line in options.lines)
            Card(
              child: ListTile(
                leading: const Icon(Icons.electrical_services_outlined),
                title: Text(line.name),
                trailing: onEditLine != null && line.metadata != null
                    ? IconButton(
                        tooltip: 'تعديل بيانات الكابينة',
                        onPressed: enabled ? () => onEditLine!(line) : null,
                        icon: const Icon(Icons.edit_outlined),
                      )
                    : null,
                subtitle: Text(
                  line.metadata == null
                      ? line.id
                      : 'المنطقة: ${line.metadata!.zone}\n'
                            'الفني: ${line.metadata!.technician}\n'
                            'المشتركون: ${line.metadata!.subscribers}\n'
                            'الحمل: ${line.metadata!.load} / ${line.metadata!.capacity} أمبير',
                ),
              ),
            ),
        const SizedBox(height: 12),
        Text(
          onEditLine == null
              ? 'قراءة فقط من السيرفر. لا يتم تعديل الإعدادات هنا.'
              : 'تعديل المنطقة والفني والسعة فقط. التسعيرة والاسم والحذف غير متاحة للتعديل.',
        ),
      ],
    );
  }
}
