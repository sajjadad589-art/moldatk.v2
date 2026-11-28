import 'package:flutter/material.dart';

import '../../auth/domain/operator_account.dart';
import '../domain/subscriber_detail.dart';
import '../domain/subscriber_profile_command.dart';

/// Preview and explicit confirmation; the parent owns authorized dispatch.
class SubscriberProfilePreview extends StatefulWidget {
  const SubscriberProfilePreview({
    required this.account,
    required this.detail,
    this.onSave,
    this.enabled = true,
    super.key,
  });

  final OperatorAccount account;
  final SubscriberDetail detail;
  final Future<void> Function(SubscriberProfileCommand)? onSave;
  final bool enabled;

  @override
  State<SubscriberProfilePreview> createState() =>
      _SubscriberProfilePreviewState();
}

class _SubscriberProfilePreviewState extends State<SubscriberProfilePreview> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  SubscriberProfileCommand? _command;
  bool _invalid = false;
  bool _confirming = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.detail.subscriber.name);
    _phone = TextEditingController(text: widget.detail.subscriber.phone);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _changed(String _) {
    setState(() {
      _command = null;
      _invalid = false;
    });
  }

  void _preview() {
    if (_confirming || !widget.enabled) return;
    try {
      final command = SubscriberProfileCommand.prepare(
        account: widget.account,
        detail: widget.detail,
        name: _name.text,
        phone: _phone.text,
      );
      setState(() {
        _command = command;
        _invalid = false;
      });
    } catch (_) {
      setState(() {
        _command = null;
        _invalid = true;
      });
    }
  }

  Future<void> _confirm() async {
    final command = _command;
    final save = widget.onSave;
    if (command == null || save == null || _confirming || !widget.enabled) {
      return;
    }
    setState(() => _confirming = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تأكيد تعديل بيانات المشترك'),
          content: Text(
            'الاسم: ${command.payload['fullName']}\n'
            'الهاتف: ${command.payload['phone']}\n'
            'لن يتم تعديل الديون أو الفواتير.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حفظ التعديل'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || !widget.enabled) return;
      setState(() => _command = null);
      await save(command);
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('تعديل الاسم والهاتف'),
        TextField(
          controller: _name,
          enabled: widget.enabled && !_confirming,
          maxLength: 200,
          onChanged: _changed,
          decoration: const InputDecoration(labelText: 'اسم المشترك'),
        ),
        TextField(
          controller: _phone,
          enabled: widget.enabled && !_confirming,
          keyboardType: TextInputType.phone,
          maxLength: 40,
          onChanged: _changed,
          decoration: const InputDecoration(labelText: 'الهاتف'),
        ),
        OutlinedButton(
          onPressed: widget.enabled && !_confirming ? _preview : null,
          child: const Text('معاينة التعديل'),
        ),
        if (_invalid) const Text('تحقق من البيانات أو عدم وجود تغيير.'),
        if (_command != null) ...[
          const Text('تم تجهيز التعديل للمعاينة. لم يُحفظ في السيرفر.'),
          if (widget.onSave != null)
            FilledButton(
              onPressed: widget.enabled && !_confirming ? _confirm : null,
              child: const Text('تأكيد التعديل في الاختبار'),
            ),
        ],
      ],
    );
  }
}
