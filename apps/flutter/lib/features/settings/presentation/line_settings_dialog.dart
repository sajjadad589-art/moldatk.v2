import 'package:flutter/material.dart';

import '../../auth/domain/operator_account.dart';
import '../../subscribers/domain/subscriber_draft.dart';
import '../domain/line_settings_command.dart';

/// No request is sent from this dialog. Its result is a validated command.
class LineSettingsDialog extends StatefulWidget {
  const LineSettingsDialog({
    required this.account,
    required this.options,
    this.line,
    super.key,
  });

  final OperatorAccount account;
  final SubscriberDraftContext options;
  final SubscriberLineOption? line;

  @override
  State<LineSettingsDialog> createState() => _LineSettingsDialogState();
}

class _LineSettingsDialogState extends State<LineSettingsDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _zone;
  late final TextEditingController _technician;
  late final TextEditingController _capacity;
  String? _error;

  @override
  void initState() {
    super.initState();
    final line = widget.line;
    _name = TextEditingController(text: line?.name ?? '');
    _zone = TextEditingController(text: line?.metadata?.zone ?? '');
    _technician = TextEditingController(text: line?.metadata?.technician ?? '');
    _capacity = TextEditingController(
      text: line?.metadata?.capacity.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _zone.dispose();
    _technician.dispose();
    _capacity.dispose();
    super.dispose();
  }

  void _confirm() {
    if (!(_form.currentState?.validate() ?? false)) return;
    try {
      final command = LineSettingsCommand.prepare(
        account: widget.account,
        options: widget.options,
        lineId: widget.line?.id,
        name: _name.text,
        zone: _zone.text,
        technician: _technician.text,
        capacity: int.parse(_capacity.text.trim()),
      );
      Navigator.pop(context, command);
    } catch (_) {
      setState(() => _error = 'تحقق من الاسم والسعة والحمل الحالي والبيانات.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.line == null ? 'إضافة كابينة' : 'تعديل الكابينة'),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                readOnly: widget.line != null,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'اسم الكابينة'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'مطلوب' : null,
              ),
              TextFormField(
                controller: _zone,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'المنطقة'),
              ),
              TextFormField(
                controller: _technician,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'الفني'),
              ),
              TextFormField(
                controller: _capacity,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'السعة بالأمبير'),
                validator: (v) {
                  final capacity = int.tryParse(v?.trim() ?? '');
                  final load = widget.line?.metadata?.load ?? 0;
                  if (capacity == null ||
                      capacity <= 0 ||
                      capacity > 999999 ||
                      capacity < load) {
                    return 'السعة غير صالحة أو أقل من الحمل الحالي';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              const Text(
                'لن يتم تعديل الفواتير أو الديون أو أسماء الكابينات القائمة.',
              ),
              if (_error != null) Text(_error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('رجوع'),
        ),
        FilledButton(onPressed: _confirm, child: const Text('تأكيد الحفظ')),
      ],
    );
  }
}
