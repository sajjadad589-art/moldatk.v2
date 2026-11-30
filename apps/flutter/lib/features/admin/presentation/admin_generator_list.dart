import 'package:flutter/material.dart';

import '../domain/admin_generator_summary.dart';
import '../domain/platform_admin_account.dart';
import 'admin_renewal_dialog.dart';
import 'admin_account_demo_dialog.dart';

class AdminGeneratorList extends StatefulWidget {
  const AdminGeneratorList({
    required this.account,
    required this.generators,
    this.demoRenewalEnabled = false,
    super.key,
  });

  final PlatformAdminAccount account;
  final List<AdminGeneratorSummary> generators;
  final bool demoRenewalEnabled;

  @override
  State<AdminGeneratorList> createState() => _AdminGeneratorListState();
}

class _AdminGeneratorListState extends State<AdminGeneratorList> {
  String _query = '';
  AdminGeneratorStatus? _filter;

  String _label(AdminGeneratorStatus status) => switch (status) {
    AdminGeneratorStatus.active => 'فعال',
    AdminGeneratorStatus.expired => 'منتهي',
    AdminGeneratorStatus.suspended => 'موقوف',
    AdminGeneratorStatus.unknown => 'غير مؤكد',
  };

  Color _color(AdminGeneratorStatus status) => switch (status) {
    AdminGeneratorStatus.active => const Color(0xFF167B46),
    AdminGeneratorStatus.expired => const Color(0xFFBE123C),
    AdminGeneratorStatus.suspended => const Color(0xFFA16207),
    AdminGeneratorStatus.unknown => Colors.blueGrey,
  };

  String _date(DateTime? date) {
    if (date == null) return '—';
    final local = date.toUtc().add(const Duration(hours: 3));
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  void _preview(AdminDemoAction action, [AdminGeneratorSummary? item]) {
    if (!widget.demoRenewalEnabled) return;
    showDialog<void>(
      context: context,
      builder: (_) => AdminAccountDemoDialog(
        account: widget.account,
        action: action,
        generator: item,
      ),
    );
  }

  void _open(AdminGeneratorSummary item) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(item.name),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('صاحب الحساب: ${item.owner}'),
              Text('الهاتف: ${item.phone}'),
              Text('المنطقة: ${item.area}'),
              Text('المشتركون: ${item.subscribers ?? '—'}'),
              Text('انتهاء الاشتراك: ${_date(item.endsAt)}'),
              Text('الحالة: ${_label(item.status)}'),
              const Divider(),
              Text(
                'صلاحية التجديد: ${widget.account.canActivate ? 'نعم' : 'لا'}',
              ),
              Text('صلاحية التعديل: ${widget.account.canEdit ? 'نعم' : 'لا'}'),
              if (widget.demoRenewalEnabled)
                OutlinedButton(
                  onPressed: widget.account.canActivate
                      ? () {
                          Navigator.pop(context);
                          showDialog<void>(
                            context: this.context,
                            builder: (_) => AdminRenewalDialog(
                              account: widget.account,
                              generator: item,
                            ),
                          );
                        }
                      : null,
                  child: const Text('معاينة تجديد الاشتراك'),
                ),
              if (widget.demoRenewalEnabled) ...[
                OutlinedButton(
                  onPressed: widget.account.canEdit
                      ? () {
                          Navigator.pop(context);
                          _preview(AdminDemoAction.email, item);
                        }
                      : null,
                  child: const Text('معاينة تعديل البريد'),
                ),
                OutlinedButton(
                  onPressed: widget.account.canActivate
                      ? () {
                          Navigator.pop(context);
                          _preview(
                            item.status == AdminGeneratorStatus.suspended
                                ? AdminDemoAction.resume
                                : AdminDemoAction.suspend,
                            item,
                          );
                        }
                      : null,
                  child: Text(
                    item.status == AdminGeneratorStatus.suspended
                        ? 'معاينة رفع التقييد'
                        : 'معاينة إيقاف الحساب',
                  ),
                ),
              ],
              const Text('عرض فقط — لا توجد عمليات حفظ متصلة بالخادم.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.generators
        .where((item) => item.matches(_query))
        .where((item) => _filter == null || item.status == _filter)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.demoRenewalEnabled)
          OutlinedButton.icon(
            onPressed: widget.account.canCreateGenerator
                ? () => _preview(AdminDemoAction.create)
                : null,
            icon: const Icon(Icons.person_add_outlined),
            label: const Text('معاينة إنشاء حساب صاحب مولدة'),
          ),
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'بحث بالاسم أو الهاتف أو المنطقة',
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            ChoiceChip(
              label: const Text('الكل'),
              selected: _filter == null,
              onSelected: (_) => setState(() => _filter = null),
            ),
            for (final state in AdminGeneratorStatus.values)
              ChoiceChip(
                label: Text(_label(state)),
                selected: _filter == state,
                onSelected: (_) => setState(() => _filter = state),
              ),
          ],
        ),
        Text('الحسابات المعروضة: ${rows.length}'),
        if (rows.isEmpty) const Text('لا توجد نتائج مطابقة.'),
        for (final item in rows)
          Card(
            child: ListTile(
              leading: const Icon(Icons.business_outlined),
              title: Text(item.name),
              subtitle: Text(
                '${item.owner} • ${item.area}\n'
                'المشتركون: ${item.subscribers ?? '—'}\n'
                'ينتهي: ${_date(item.endsAt)}',
              ),
              isThreeLine: true,
              trailing: Text(
                _label(item.status),
                style: TextStyle(
                  color: _color(item.status),
                  fontWeight: FontWeight.bold,
                ),
              ),
              onTap: () => _open(item),
            ),
          ),
        Text(
          'صلاحية إنشاء الحسابات: ${widget.account.canCreateGenerator ? 'نعم' : 'لا'}',
        ),
      ],
    );
  }
}
