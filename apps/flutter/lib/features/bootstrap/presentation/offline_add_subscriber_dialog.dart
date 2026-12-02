import 'package:flutter/material.dart';

import '../../../app/moldatk_dialog.dart';
import '../../../app/moldatk_theme.dart';
import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../../settings/domain/tariff_amount_input.dart';
import '../domain/offline_demo_ledger.dart';

typedef OfflineSubscriberDraft = ({
  String name,
  int amperes,
  int cabinId,
  String tier,
});

class OfflineAddSubscriberDialog extends StatefulWidget {
  const OfflineAddSubscriberDialog({
    required this.cabins,
    required this.tariffs,
    required this.tierLabels,
    super.key,
  });

  final List<DemoCabin> cabins;
  final Map<String, DemoTariff> tariffs;
  final Map<String, String> tierLabels;

  @override
  State<OfflineAddSubscriberDialog> createState() =>
      _OfflineAddSubscriberDialogState();
}

class _OfflineAddSubscriberDialogState
    extends State<OfflineAddSubscriberDialog> {
  final _form = GlobalKey<FormState>();
  var _name = '';
  var _amperes = '';
  late int _cabinId = widget.cabins.first.id;
  late String _tier = widget.tariffs.containsKey('normal')
      ? 'normal'
      : widget.tariffs.keys.first;

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop<OfflineSubscriberDraft>(context, (
      name: _name.trim(),
      amperes: parseTariffAmount(_amperes)!,
      cabinId: _cabinId,
      tier: _tier,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tariff = widget.tariffs[_tier]!;
    return MoldatkDialog(
      icon: Icons.person_add_alt_1_rounded,
      title: const Text('إضافة مشترك جديد'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'اسم المشترك',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              onChanged: (value) => _name = value,
              validator: (value) => _name.trim().isEmpty || _name.length > 100
                  ? 'أدخل اسماً صحيحاً'
                  : null,
            ),
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: MoldatkTheme.menuRadius,
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'تفاصيل الاشتراك',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    TextFormField(
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'عدد الأمبيرات',
                        prefixIcon: Icon(Icons.bolt_outlined),
                      ),
                      onChanged: (value) => _amperes = value,
                      validator: (value) {
                        final amperes = parseTariffAmount(_amperes);
                        return amperes == null || amperes < 1 || amperes > 100
                            ? 'أدخل عدداً من 1 إلى 100'
                            : null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _tier,
                      borderRadius: MoldatkTheme.menuRadius,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'نوع الاشتراك',
                        prefixIcon: Icon(Icons.layers_outlined),
                      ),
                      items: [
                        for (final key in widget.tariffs.keys)
                          DropdownMenuItem(
                            value: key,
                            child: Text(
                              widget.tierLabels[key] ?? key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _tier = value);
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                      child: Text(
                        'سعر الأمبير: ${LegacyOwnerDashboard.money(tariff.rate)}'
                        '${tariff.fixedFee > 0 ? ' + رسوم ثابتة ${LegacyOwnerDashboard.money(tariff.fixedFee)}' : ''}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    DropdownButtonFormField<int>(
                      initialValue: _cabinId,
                      borderRadius: MoldatkTheme.menuRadius,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'الكابينة',
                        prefixIcon: Icon(Icons.electrical_services_outlined),
                      ),
                      items: [
                        for (final cabin in widget.cabins)
                          DropdownMenuItem(
                            value: cabin.id,
                            child: Text(
                              cabin.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => _cabinId = value ?? _cabinId,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _save,
          icon: const Icon(Icons.check_rounded),
          label: const Text('حفظ المشترك'),
        ),
      ],
    );
  }
}
