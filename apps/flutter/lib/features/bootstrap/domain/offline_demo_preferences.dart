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

class DemoReceiptTemplate {
  const DemoReceiptTemplate({
    this.heading = '',
    this.footer = '',
    this.showCollector = true,
    this.showCabin = true,
    this.showTariff = true,
  });

  final String heading;
  final String footer;
  final bool showCollector;
  final bool showCabin;
  final bool showTariff;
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
