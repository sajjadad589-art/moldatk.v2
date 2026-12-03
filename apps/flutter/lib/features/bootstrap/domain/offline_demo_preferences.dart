import 'dart:convert';

class DemoGeneratorDetails {
  const DemoGeneratorDetails({
    this.name = '',
    this.engine = '',
    this.kva = 0,
    this.amperes = 0,
    this.tankLiters = 0,
    this.litersPerHour = 0,
    this.manager = '',
    this.phone = '',
  });

  final String name;
  final String engine;
  final int kva;
  final int amperes;
  final int tankLiters;
  final double litersPerHour;
  final String manager;
  final String phone;
}

enum DemoReceiptField {
  logo('الشعار'),
  brand('اسم النظام'),
  generator('اسم المولدة'),
  subtitle('العنوان الفرعي'),
  date('التاريخ'),
  number('رقم الوصل'),
  subscriber('اسم المشترك'),
  subscriberNumber('رقم المشترك'),
  phone('هاتف المشترك'),
  ownerPhone('هاتف الإدارة'),
  address('عنوان المولدة'),
  cabin('الكابينة'),
  collector('الجابي'),
  month('شهر التسديد'),
  amperes('عدد الأمبيرات'),
  tariff('سعر الأمبير والرسم الثابت'),
  method('طريقة التسديد'),
  status('حالة التسديد'),
  previousDebt('الدين السابق'),
  charge('استحقاق الشهر الحالي'),
  debtBefore('الإجمالي قبل التسديد'),
  previousPayment('تسديد الدين السابق'),
  currentPayment('تسديد الشهر الحالي'),
  paid('المبلغ المستلم'),
  waived('المبلغ المعفى'),
  debtAfter('المتبقي بعد التسديد'),
  allocations('تفاصيل توزيع التسديد'),
  thanks('عبارة الشكر'),
  qr('باركود واجهة الزبون'),
  footer('الملاحظات'),
  systemFooter('تذييل النظام');

  const DemoReceiptField(this.label);
  final String label;
}

Uri? receiptPortalUri(String input) {
  final value = input.trim();
  final uri = Uri.tryParse(value);
  if (value.length > 512 ||
      RegExp(r'\s').hasMatch(value) ||
      uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.toString().length > 512) {
    return null;
  }
  return uri;
}

class DemoReceiptTemplate {
  const DemoReceiptTemplate({
    this.heading = '',
    this.footer = '',
    this.showCollector = true,
    this.showCabin = true,
    this.showTariff = true,
    this.subtitle = '',
    this.ownerPhone = '',
    this.address = '',
    this.qrUrl = '',
    this.qrCaption = 'امسح الرمز لمتابعة حسابك',
    this.thanks = 'شكراً لتسديدكم',
    this.systemFooter = 'نظام إدارة المولدات والجباية',
    this.hidden = const {},
  });

  final String heading;
  final String footer;
  final bool showCollector;
  final bool showCabin;
  final bool showTariff;
  final String subtitle,
      ownerPhone,
      address,
      qrUrl,
      qrCaption,
      thanks,
      systemFooter;
  final Set<DemoReceiptField> hidden;

  bool shows(DemoReceiptField field) =>
      !hidden.contains(field) &&
      switch (field) {
        DemoReceiptField.collector => showCollector,
        DemoReceiptField.cabin => showCabin,
        DemoReceiptField.tariff => showTariff,
        _ => true,
      };
}

/// Separate portable format for this preview's local data.
class OfflineDemoBackup {
  static const _format = 'moldatk-offline-demo-backup';

  static String encode(String journal) => jsonEncode({
    'format': _format,
    'version': 1,
    'journal': jsonDecode(journal),
  });

  static String decode(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map ||
        decoded['format'] != _format ||
        decoded['version'] != 1 ||
        decoded['journal'] is! Map) {
      throw const FormatException('Unsupported demo backup');
    }
    return jsonEncode(decoded['journal']);
  }
}
