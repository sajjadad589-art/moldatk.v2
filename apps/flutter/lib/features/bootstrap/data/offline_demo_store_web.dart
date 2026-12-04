import '../domain/offline_demo_ledger.dart';

/// Browser preview only: synthetic records live in memory for this page.
/// Do not store customer data or credentials in the demo browser.
class OfflineDemoStore {
  static Future<OfflineDemoLedger> openOnDevice() async => OfflineDemoLedger();
}
