import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../app/moldatk_dialog.dart';
import '../../../app/moldatk_theme.dart';

import '../../settings/domain/tariff_amount_input.dart';
import '../domain/offline_demo_ledger.dart';
import '../domain/offline_demo_preferences.dart';
import '../../payments/domain/payment_plan.dart';
import 'offline_demo_receipt.dart';

class OfflineDemoGeneratorForm extends StatefulWidget {
  const OfflineDemoGeneratorForm({
    required this.ledger,
    required this.onSaved,
    super.key,
  });

  final OfflineDemoLedger ledger;
  final VoidCallback onSaved;

  @override
  State<OfflineDemoGeneratorForm> createState() =>
      _OfflineDemoGeneratorFormState();
}

class _OfflineDemoGeneratorFormState extends State<OfflineDemoGeneratorForm> {
  final _form = GlobalKey<FormState>();

  late final _fields = <(String, String, int)>[
    ('اسم محطة التوليد / المولد', widget.ledger.generator.name, 100),
    ('طراز المحرك', widget.ledger.generator.engine, 100),
    ('القدرة التوليدية (kVA)', _number(widget.ledger.generator.kva), 7),
    ('أقصى تيار خرج (أمبير)', _number(widget.ledger.generator.amperes), 7),
    ('سعة خزان الوقود (لتر)', _number(widget.ledger.generator.tankLiters), 7),
    (
      'استهلاك الوقود (لتر/ساعة)',
      _number(widget.ledger.generator.litersPerHour),
      12,
    ),
    ('اسم صاحب المحطة أو المدير', widget.ledger.generator.manager, 100),
    ('هاتف الإدارة', widget.ledger.generator.phone, 25),
  ];
  late final _input = [for (final field in _fields) field.$2];

  static String _number(num value) => value == 0 ? '' : value.toString();

  static double? _fuelUse(String value) {
    final parts = value.trim().replaceAll('٫', '.').split('.');
    final whole = parseTariffAmount(parts.first);
    if (whole == null || parts.length > 2) return null;
    if (parts.length == 1) return whole.toDouble();
    final fraction = parseTariffAmount(parts.last);
    if (fraction == null) return null;
    return double.tryParse(
      '$whole.${fraction.toString().padLeft(parts.last.length, '0')}',
    );
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    _form.currentState!.save();
    try {
      widget.ledger.saveGenerator(
        DemoGeneratorDetails(
          name: _input[0],
          engine: _input[1],
          kva: parseTariffAmount(_input[2]) ?? 0,
          amperes: parseTariffAmount(_input[3]) ?? 0,
          tankLiters: parseTariffAmount(_input[4]) ?? 0,
          litersPerHour: _fuelUse(_input[5]) ?? 0,
          manager: _input[6],
          phone: _input[7],
        ),
      );
      widget.onSaved();
      _notice(context, 'تم حفظ مواصفات المولد على الجهاز.');
    } on FormatException {
      _notice(context, 'تعذر حفظ مواصفات المولد.');
    }
  }

  Widget _field(int index) {
    final (label, initial, maxLength) = _fields[index];
    return TextFormField(
      initialValue: initial,
      maxLength: maxLength,
      textInputAction: index == _fields.length - 1
          ? TextInputAction.done
          : TextInputAction.next,
      decoration: InputDecoration(labelText: label, counterText: ''),
      keyboardType: switch (index) {
        2 || 3 || 4 => TextInputType.number,
        5 => const TextInputType.numberWithOptions(decimal: true),
        7 => TextInputType.phone,
        _ => TextInputType.text,
      },
      validator: (input) {
        final value = input?.trim() ?? '';
        if (index < 2 || index > 5 || value.isEmpty) return null;
        final number = index == 5 ? _fuelUse(value) : parseTariffAmount(value);
        return number == null || number > 1000000
            ? 'أدخل قيمة صحيحة بين صفر ومليون'
            : null;
      },
      onSaved: (value) => _input[index] = value ?? '',
    );
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (title, icon, indices) in const [
          ('المحرك والقدرة', Icons.bolt_outlined, [0, 1, 2, 3]),
          ('الوقود', Icons.local_gas_station_outlined, [4, 5]),
          ('بيانات الإدارة', Icons.manage_accounts_outlined, [6, 7]),
        ]) ...[
          MoldatkDialogGroup(
            title: title,
            icon: icon,
            children: [
              for (final index in indices)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: _field(index),
                ),
              const SizedBox(height: 12),
            ],
          ),
          const SizedBox(height: 8),
        ],
        FilledButton.icon(
          onPressed: _save,
          icon: const Icon(Icons.check_rounded),
          label: const Text('حفظ مواصفات المولد'),
        ),
      ],
    ),
  );
}

class OfflineDemoReceiptTemplateForm extends StatefulWidget {
  const OfflineDemoReceiptTemplateForm({required this.ledger, super.key});

  final OfflineDemoLedger ledger;

  @override
  State<OfflineDemoReceiptTemplateForm> createState() =>
      _OfflineDemoReceiptTemplateFormState();
}

class _OfflineDemoReceiptTemplateFormState
    extends State<OfflineDemoReceiptTemplateForm> {
  final _form = GlobalKey<FormState>();
  late final _saved = widget.ledger.receiptTemplate;
  late final _hidden = {
    for (final field in DemoReceiptField.values)
      if (!_saved.shows(field)) field,
  };
  late final _texts = <String, String>{
    'heading': _saved.heading,
    'subtitle': _saved.subtitle,
    'ownerPhone': _saved.ownerPhone,
    'address': _saved.address,
    'footer': _saved.footer,
    'thanks': _saved.thanks,
    'systemFooter': _saved.systemFooter,
    'qrUrl': _saved.qrUrl,
    'qrCaption': _saved.qrCaption,
  };

  DemoReceiptTemplate? _draft() {
    if (!_form.currentState!.validate()) return null;
    return DemoReceiptTemplate(
      heading: _texts['heading']!.trim(),
      subtitle: _texts['subtitle']!.trim(),
      ownerPhone: _texts['ownerPhone']!.trim(),
      address: _texts['address']!.trim(),
      footer: _texts['footer']!.trim(),
      thanks: _texts['thanks']!.trim(),
      systemFooter: _texts['systemFooter']!.trim(),
      qrUrl: _texts['qrUrl']!.trim(),
      qrCaption: _texts['qrCaption']!.trim(),
      hidden: Set.unmodifiable(_hidden),
    );
  }

  void _save() {
    final draft = _draft();
    if (draft == null) return;
    try {
      widget.ledger.saveReceiptTemplate(draft);
      _notice(context, 'تم حفظ قالب الوصل.');
    } on FormatException {
      _notice(context, 'تعذر حفظ قالب الوصل.');
    }
  }

  void _preview() {
    final draft = _draft();
    if (draft == null) return;
    final month = widget.ledger.activeMonth;
    final receipt = DemoReceipt(
      id: 1,
      subscriberId: 85,
      subscriberName: 'مشترك تجريبي',
      subscriberPhone: '07700000000',
      cabinName: 'كابينة 1',
      collectorName: 'جابي تجريبي',
      amount: 35000,
      amperes: 5,
      invoiceRate: 10000,
      charge: 50000,
      previousDebtBefore: 15000,
      debtBefore: 65000,
      debtAfter: 30000,
      issuedMonth: month,
      issuedAt: DateTime.now().toUtc(),
      method: DemoPaymentMethod.partial,
      allocations: [
        PaymentAllocation(
          invoiceId: 'sample-prior',
          month: DateTime(
            int.parse(month.substring(0, 4)),
            int.parse(month.substring(5)) - 1,
          ).toIso8601String().substring(0, 7),
          amount: 15000,
          paidAfter: 15000,
          remainingAfter: 0,
        ),
        PaymentAllocation(
          invoiceId: 'sample-current',
          month: month,
          amount: 20000,
          paidAfter: 20000,
          remainingAfter: 30000,
        ),
      ],
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OfflineDemoReceipt(
          receipt: receipt,
          template: draft,
          generator: widget.ledger.generator,
          sample: true,
        ),
      ),
    );
  }

  Widget _textField(String key, String label, int limit, {int lines = 1}) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: TextFormField(
          initialValue: _texts[key],
          maxLength: limit,
          maxLines: lines,
          keyboardType: key == 'qrUrl' ? TextInputType.url : TextInputType.text,
          decoration: InputDecoration(labelText: label, counterText: ''),
          validator: key == 'qrUrl'
              ? (value) =>
                    value == null ||
                        value.trim().isEmpty ||
                        receiptPortalUri(value) != null
                    ? null
                    : 'أدخل رابط HTTPS صالحاً'
              : null,
          onChanged: (value) => _texts[key] = value,
        ),
      );

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MoldatkDialogGroup(
          title: 'بيانات الوصل القابلة للتعديل',
          icon: Icons.edit_note_outlined,
          children: [
            _textField('heading', 'اسم المولدة على الوصل', 80),
            _textField('subtitle', 'العنوان الفرعي', 160),
            _textField('ownerPhone', 'هاتف الإدارة', 80),
            _textField('address', 'عنوان المولدة', 160),
            _textField('footer', 'ملاحظات أسفل الوصل', 160, lines: 2),
            _textField('thanks', 'عبارة الشكر', 160),
            _textField('systemFooter', 'تذييل النظام', 160),
            const SizedBox(height: 12),
          ],
        ),
        MoldatkDialogGroup(
          title: 'باركود واجهة الزبون',
          icon: Icons.qr_code_rounded,
          children: [
            _textField('qrUrl', 'رابط واجهة الزبون (HTTPS)', 512),
            _textField('qrCaption', 'العبارة فوق الرمز', 160),
            const SizedBox(height: 12),
          ],
        ),
        OutlinedButton.icon(
          onPressed: _preview,
          icon: const Icon(Icons.receipt_long_outlined),
          label: const Text('معاينة الوصل'),
        ),
        Card(
          child: ExpansionTile(
            title: const Text('إظهار وإخفاء محتويات الوصل'),
            leading: const Icon(Icons.checklist_rounded),
            children: [
              for (final field in DemoReceiptField.values)
                CheckboxListTile(
                  dense: true,
                  title: Text(field.label),
                  value: !_hidden.contains(field),
                  onChanged: (show) => setState(() {
                    if (show == true) {
                      _hidden.remove(field);
                    } else {
                      _hidden.add(field);
                    }
                  }),
                ),
            ],
          ),
        ),
        FilledButton.icon(
          onPressed: _save,
          icon: const Icon(Icons.check_rounded),
          label: const Text('حفظ قالب الوصل'),
        ),
      ],
    ),
  );
}

enum _ActivityKind {
  all('كافة الحركات'),
  payment('التسديدات'),
  cancellation('الإلغاءات'),
  tariff('التسعيرة'),
  subscribers('المشتركون'),
  generator('المولد والشبكة'),
  settings('الإدارة والإعدادات');

  const _ActivityKind(this.label);

  final String label;
}

class OfflineDemoActivity extends StatefulWidget {
  const OfflineDemoActivity({required this.ledger, super.key});

  final OfflineDemoLedger ledger;

  @override
  State<OfflineDemoActivity> createState() => _OfflineDemoActivityState();
}

class _OfflineDemoActivityState extends State<OfflineDemoActivity> {
  var _filter = _ActivityKind.all;
  var _limit = 30;

  static (_ActivityKind, String) _label(
    String operation,
  ) => switch (operation) {
    'collect' => (_ActivityKind.payment, 'استلام تسديد'),
    'reverse' => (_ActivityKind.cancellation, 'إلغاء تسديد'),
    'rate' || 'tierRate' => (_ActivityKind.tariff, 'تعديل تسعيرة'),
    'subscriptionType' => (_ActivityKind.tariff, 'حفظ نوع اشتراك'),
    'monthlyTariff' => (_ActivityKind.tariff, 'حفظ تسعيرة شهرية'),
    'prepareMonthlyTariff' => (_ActivityKind.tariff, 'تجهيز تسعيرة شهر جديد'),
    'applyActiveTariff' => (_ActivityKind.tariff, 'اعتماد تسعيرة الشهر النشط'),
    'add' => (_ActivityKind.subscribers, 'إضافة مشترك'),
    'rename' || 'profile' => (_ActivityKind.subscribers, 'تعديل مشترك'),
    'move' => (_ActivityKind.subscribers, 'نقل مشترك إلى كابينة'),
    'amperes' => (_ActivityKind.subscribers, 'تعديل أمبيرات مشترك'),
    'discount' => (_ActivityKind.subscribers, 'تعديل خصم'),
    'exemption' => (_ActivityKind.subscribers, 'تعديل إعفاء'),
    'cabin' => (_ActivityKind.generator, 'حفظ كابينة'),
    'generator' => (_ActivityKind.generator, 'حفظ مواصفات المولد'),
    'month' => (_ActivityKind.settings, 'اعتماد شهر جديد'),
    'collector' => (_ActivityKind.settings, 'حفظ إعدادات جابي'),
    'reset' => (_ActivityKind.settings, 'تصفير رصيد القاصة'),
    'receiptTemplate' => (_ActivityKind.settings, 'حفظ قالب الوصل'),
    _ => (_ActivityKind.settings, 'عملية محلية'),
  };

  @override
  Widget build(BuildContext context) {
    final matching = widget.ledger.activity
        .map((event) => (event.$1, _label(event.$2)))
        .where(
          (event) => _filter == _ActivityKind.all || event.$2.$1 == _filter,
        )
        .take(_limit + 1)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InputDecorator(
          decoration: const InputDecoration(labelText: 'تصفية حسب نوع الحركة'),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<_ActivityKind>(
              borderRadius: MoldatkTheme.menuRadius,
              value: _filter,
              isDense: true,
              items: [
                for (final kind in _ActivityKind.values)
                  DropdownMenuItem(value: kind, child: Text(kind.label)),
              ],
              onChanged: (value) => setState(() {
                _filter = value ?? _ActivityKind.all;
                _limit = 30;
              }),
            ),
          ),
        ),
        if (matching.isEmpty)
          const ListTile(title: Text('لا توجد حركات ضمن هذا الاختيار.')),
        for (final (number, (_, title)) in matching.take(_limit))
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(title),
            subtitle: Text('الحركة رقم $number'),
          ),
        if (matching.length > _limit)
          OutlinedButton(
            onPressed: () => setState(() => _limit += 30),
            child: const Text('عرض حركات أقدم'),
          ),
      ],
    );
  }
}

class OfflineDemoBackupControls extends StatefulWidget {
  const OfflineDemoBackupControls({
    required this.ledger,
    required this.onRestore,
    super.key,
  });

  final OfflineDemoLedger ledger;
  final ValueChanged<OfflineDemoLedger> onRestore;

  @override
  State<OfflineDemoBackupControls> createState() =>
      _OfflineDemoBackupControlsState();
}

class _OfflineDemoBackupControlsState extends State<OfflineDemoBackupControls> {
  static const _maxBytes = OfflineDemoLedger.maxJournalBytes + 1024;
  var _busy = false;

  Future<void> _export() async {
    final data = utf8.encode(OfflineDemoBackup.encode(widget.ledger.journal));
    if (data.length > _maxBytes) {
      throw const FormatException('Demo backup exceeds size limit');
    }
    final date = DateTime.now().toIso8601String().split('T').first;
    final saved = await FilePicker.platform.saveFile(
      fileName: 'moldatk-demo-$date.json',
      type: FileType.custom,
      allowedExtensions: const ['json'],
      bytes: data,
    );
    if (mounted && saved != null) {
      _notice(context, 'تم تصدير النسخة الاحتياطية.');
    }
  }

  Future<void> _import() async {
    final ledger = widget.ledger;
    final expected = ledger.savedOperations;
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withReadStream: true,
    );
    if (!mounted || picked == null) return;
    final file = picked.files.single;
    if (file.size > _maxBytes || file.readStream == null) {
      throw const FormatException(
        'Demo backup exceeds size limit or is unreadable',
      );
    }
    final data = BytesBuilder(copy: false);
    await for (final chunk in file.readStream!) {
      if (data.length + chunk.length > _maxBytes) {
        throw const FormatException('Demo backup exceeds size limit');
      }
      data.add(chunk);
    }
    final source = utf8.decode(data.takeBytes());
    final preview = OfflineDemoLedger.restore(OfflineDemoBackup.decode(source));
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => MoldatkDialog(
        title: const Text('استعادة النسخة الاحتياطية'),
        content: Text(
          'تحتوي النسخة على ${preview.savedOperations} حركة. '
          'الاستعادة تستبدل بيانات التجربة الحالية على هذا الجهاز. '
          'صدّر نسخة من بياناتك الحالية أولاً إذا كنت تريد الاحتفاظ بها.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('استعادة واستبدال البيانات'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (widget.ledger != ledger || ledger.savedOperations != expected) {
      _notice(context, 'تغيّرت البيانات أثناء الاستعادة. اختر النسخة من جديد.');
      return;
    }
    widget.onRestore(ledger.restoreBackup(source));
    _notice(context, 'تمت استعادة النسخة الاحتياطية على الجهاز.');
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on Exception {
      if (mounted) _notice(context, failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const ListTile(
        leading: Icon(Icons.storage_outlined),
        title: Text('التخزين المحلي'),
        subtitle: Text(
          'تحتوي النسخة على بيانات التجربة وقد تتضمن أسماء وأرقام هواتف. احفظها بمكان آمن.',
        ),
      ),
      FilledButton.icon(
        onPressed: _busy
            ? null
            : () => _run(_export, 'تعذر تصدير النسخة الاحتياطية.'),
        icon: const Icon(Icons.save_alt),
        label: const Text('تصدير نسخة احتياطية'),
      ),
      OutlinedButton.icon(
        onPressed: _busy
            ? null
            : () => _run(
                _import,
                'تعذر فتح الملف. اختر نسخة JSON صادرة من هذا التطبيق.',
              ),
        icon: const Icon(Icons.restore),
        label: const Text('استعادة نسخة احتياطية'),
      ),
      ListTile(
        title: const Text('العمليات المحلية المحفوظة'),
        trailing: Text('${widget.ledger.savedOperations}'),
      ),
    ],
  );
}

void _notice(BuildContext context, String message) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(message)));
