import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr/qr.dart';

import '../../../app/moldatk_theme.dart';
import '../../auth/presentation/legacy_login_screen.dart' show MoldatkMark;
import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../../printing/data/sunmi_printer_discovery.dart';
import '../domain/offline_demo_ledger.dart';
import '../domain/offline_demo_preferences.dart';
import 'offline_connection_button.dart';

enum _ReceiptOutput { system, pdf, sunmi }

/// Synthetic receipt only. Never submitted to the financial printer endpoint.
class OfflineDemoReceipt extends StatefulWidget {
  const OfflineDemoReceipt({
    required this.receipt,
    this.template = const DemoReceiptTemplate(),
    this.generator = const DemoGeneratorDetails(),
    this.sample = false,
    super.key,
  });

  final DemoReceipt receipt;
  final DemoReceiptTemplate template;
  final DemoGeneratorDetails generator;
  final bool sample;

  static const warning = 'إيصال تجريبي — غير صالح للتحصيل الفعلي';

  @override
  State<OfflineDemoReceipt> createState() => _OfflineDemoReceiptState();
}

class _OfflineDemoReceiptState extends State<OfflineDemoReceipt> {
  DemoReceipt get receipt => widget.receipt;
  DemoReceiptTemplate get template => widget.template;
  DemoGeneratorDetails get generator => widget.generator;
  var _printing = false;

  String get _heading => template.heading.isNotEmpty
      ? template.heading
      : generator.name.isNotEmpty
      ? generator.name
      : 'المولدة';

  String get _ownerPhone =>
      template.ownerPhone.isNotEmpty ? template.ownerPhone : generator.phone;

  String _money(int amount) => LegacyOwnerDashboard.money(amount);

  String get _issueDate {
    final date = receipt.issuedAt?.toUtc().add(const Duration(hours: 3));
    if (date == null) return '';
    final timestamp = date.toIso8601String();
    return '${timestamp.substring(0, 10)} ${timestamp.substring(11, 16)}';
  }

  List<(String, String)> get _rows {
    const f = DemoReceiptField.values;
    final currentPayment = receipt.allocations
        .where((allocation) => allocation.month == receipt.issuedMonth)
        .fold<int>(0, (sum, allocation) => sum + allocation.amount);
    final previousPayment = receipt.allocations
        .where((allocation) => allocation.month != receipt.issuedMonth)
        .fold<int>(0, (sum, allocation) => sum + allocation.amount);
    final previousDebt =
        receipt.previousDebtBefore ?? receipt.debtBefore - receipt.charge;
    final values = <DemoReceiptField, String>{
      DemoReceiptField.number: 'DEMO-${receipt.id}',
      DemoReceiptField.date: _issueDate,
      DemoReceiptField.ownerPhone: _ownerPhone,
      DemoReceiptField.address: template.address,
      DemoReceiptField.subscriber: receipt.subscriberName,
      DemoReceiptField.subscriberNumber: '${receipt.subscriberId}',
      DemoReceiptField.phone: receipt.subscriberPhone,
      DemoReceiptField.cabin: receipt.cabinName,
      DemoReceiptField.amperes: '${receipt.amperes} أمبير',
      DemoReceiptField.tariff: _money(receipt.invoiceRate),
      DemoReceiptField.month: receipt.issuedMonth,
      DemoReceiptField.status: receipt.reversed
          ? 'ملغى'
          : receipt.method == DemoPaymentMethod.free
          ? 'مجاني'
          : receipt.debtAfter == 0
          ? 'مسدد'
          : 'تسديد جزئي',
      DemoReceiptField.method: receipt.method.label,
      DemoReceiptField.collector: receipt.collectorName ?? '',
      DemoReceiptField.previousDebt: previousDebt > 0
          ? _money(previousDebt)
          : '',
      DemoReceiptField.charge: _money(receipt.charge),
      DemoReceiptField.debtBefore: _money(receipt.debtBefore),
      DemoReceiptField.previousPayment: previousPayment > 0
          ? _money(previousPayment)
          : '',
      DemoReceiptField.currentPayment: currentPayment > 0
          ? _money(currentPayment)
          : '',
      DemoReceiptField.waived: receipt.waivedAmount > 0
          ? _money(receipt.waivedAmount)
          : '',
      DemoReceiptField.debtAfter: _money(receipt.debtAfter),
      DemoReceiptField.paid: _money(receipt.amount),
    };
    return [
      for (final field in f)
        if (template.shows(field) && (values[field]?.isNotEmpty ?? false)) ...[
          (
            field == DemoReceiptField.tariff ? 'سعر الأمبير' : field.label,
            values[field]!,
          ),
          if (field == DemoReceiptField.tariff && receipt.fixedFee != 0)
            ('الرسم الثابت', _money(receipt.fixedFee)),
        ],
      if (template.shows(DemoReceiptField.allocations))
        for (final allocation in receipt.allocations)
          ('تسديد شهر ${allocation.month}', _money(allocation.amount)),
    ];
  }

  QrImage? get _qr {
    if (!template.shows(DemoReceiptField.qr)) return null;
    final uri = receiptPortalUri(template.qrUrl);
    if (uri == null) return null;
    return QrImage(
      QrCode.fromData(
        data: uri.toString(),
        errorCorrectLevel: QrErrorCorrectLevel.M,
      ),
    );
  }

  List<String> get _headers => [
    if (template.shows(DemoReceiptField.brand)) 'مولدتك',
    if (template.shows(DemoReceiptField.generator)) _heading,
    if (template.shows(DemoReceiptField.subtitle) &&
        template.subtitle.isNotEmpty)
      template.subtitle,
  ];

  List<String> get _footers => [
    if (template.shows(DemoReceiptField.thanks) && template.thanks.isNotEmpty)
      template.thanks,
    if (template.shows(DemoReceiptField.footer) && template.footer.isNotEmpty)
      template.footer,
  ];

  String get _systemFooter => template.shows(DemoReceiptField.systemFooter)
      ? template.systemFooter
      : '';

  Future<void> _print(BuildContext context, _ReceiptOutput output) async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final qr = _qr;
      final qrDataUrl = qr == null ? null : await _qrDataUrl(qr);
      if (!context.mounted) return;
      final fields = <String, Object?>{
        'headers': _headers,
        'rows': [
          for (final (label, value) in _rows) [label, value],
        ],
        'footers': _footers,
        'showLogo': template.shows(DemoReceiptField.logo),
        'qrCaption': template.qrCaption,
        'footerSystemText': _systemFooter,
        'qrDataUrl': ?qrDataUrl,
      };
      const printer = SunmiPrinterDiscovery();
      if (output == _ReceiptOutput.pdf) {
        final pdf = await printer.createDemoReceiptPdf(fields);
        if (!context.mounted) return;
        if (pdf == null) {
          _printNotice('حفظ PDF متاح في نسخة أندرويد.');
          return;
        }
        final saved = await FilePicker.platform.saveFile(
          fileName: 'Moldatk-DEMO-${receipt.id}.pdf',
          type: FileType.custom,
          allowedExtensions: const ['pdf'],
          bytes: pdf,
        );
        if (mounted && saved != null) _printNotice('تم حفظ الوصل كملف PDF.');
        return;
      }
      final system = output == _ReceiptOutput.system;
      final outcome = await (system
          ? printer.openDemoPrintDialog(fields)
          : printer.printDemoReceipt(fields));
      if (!context.mounted) return;
      _printNotice(switch (outcome) {
        SunmiDiagnosticResult.unavailable =>
          system
              ? 'خدمة الطباعة غير متاحة على هذا الجهاز.'
              : 'طابعة SUNMI غير متاحة. جرّب طباعة من الجهاز.',
        SunmiDiagnosticResult.busy => 'الطابعة مشغولة.',
        SunmiDiagnosticResult.submitted =>
          system
              ? 'تم فتح نافذة الطباعة من الجهاز.'
              : 'أُرسل الوصل للطابعة. تحقق من الورقة.',
        SunmiDiagnosticResult.unknown =>
          'تعذر تأكيد نتيجة الطباعة. تحقق من الطابعة.',
      });
    } on Exception {
      if (context.mounted) _printNotice('تعذر تجهيز الوصل للطباعة.');
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  void _printNotice(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.sample ? 'معاينة نموذج الوصل' : 'معاينة الإيصال'),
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
                  if (template.shows(DemoReceiptField.logo))
                    const Center(child: MoldatkMark(size: 42)),
                  for (final header in _headers)
                    Text(
                      header,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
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
                      OfflineDemoReceipt.warning,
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
                  for (final footer in _footers)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(footer, textAlign: TextAlign.center),
                    ),
                  if (_qr case final qr?)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        children: [
                          Text(template.qrCaption, textAlign: TextAlign.center),
                          Semantics(
                            label: 'باركود واجهة الزبون',
                            image: true,
                            child: CustomPaint(
                              size: const Size.square(145),
                              painter: _ReceiptQr(qr),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_systemFooter.isNotEmpty)
                    Text(_systemFooter, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(
                  text: [
                    OfflineDemoReceipt.warning,
                    ..._headers,
                    for (final (label, value) in _rows) '$label: $value',
                    ..._footers,
                    if (_qr != null) template.qrUrl,
                    if (_systemFooter.isNotEmpty) _systemFooter,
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
          FilledButton.icon(
            onPressed: _printing
                ? null
                : () => _print(context, _ReceiptOutput.system),
            icon: const Icon(Icons.print_outlined),
            label: const Text('طباعة من الجهاز'),
          ),
          OutlinedButton.icon(
            onPressed: _printing
                ? null
                : () => _print(context, _ReceiptOutput.pdf),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('حفظ PDF للطباعة'),
          ),
          OutlinedButton.icon(
            onPressed: _printing
                ? null
                : () => _print(context, _ReceiptOutput.sunmi),
            icon: const Icon(Icons.print_outlined),
            label: const Text('طباعة SUNMI'),
          ),
        ],
      ),
    ),
  );
}

class _ReceiptQr extends CustomPainter {
  const _ReceiptQr(this.qr);

  final QrImage qr;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final side = (size.shortestSide / (qr.moduleCount + 8)).floorToDouble();
    final offset = (size.shortestSide - qr.moduleCount * side) / 2;
    final ink = Paint()..color = Colors.black;
    for (var row = 0; row < qr.moduleCount; row++) {
      for (var column = 0; column < qr.moduleCount; column++) {
        if (qr.isDark(row, column)) {
          canvas.drawRect(
            Rect.fromLTWH(
              offset + column * side,
              offset + row * side,
              side,
              side,
            ),
            ink,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_ReceiptQr oldDelegate) => oldDelegate.qr != qr;
}

Future<String> _qrDataUrl(QrImage qr) async {
  const side = 312;
  final recorder = ui.PictureRecorder();
  _ReceiptQr(qr).paint(Canvas(recorder), const Size.square(312));
  final picture = recorder.endRecording();
  final image = await picture.toImage(side, side);
  try {
    final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    return 'data:image/png;base64,${base64Encode(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes))}';
  } finally {
    image.dispose();
    picture.dispose();
  }
}
