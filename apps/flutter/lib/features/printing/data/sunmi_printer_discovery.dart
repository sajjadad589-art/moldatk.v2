import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../domain/confirmed_receipt_payload.dart';

enum SunmiDiagnosticResult { unavailable, busy, submitted, unknown }

/// Diagnostic only. Financial receipt submission remains disabled.
class SunmiPrinterDiscovery {
  const SunmiPrinterDiscovery({this.timeout = const Duration(seconds: 20)});

  final Duration timeout;

  static const channel = MethodChannel('moldatk/sunmi');

  Future<SunmiDiagnosticResult> printDiagnostic() =>
      _printTest('printDiagnostic');

  Future<SunmiDiagnosticResult> printSampleReceipt() =>
      _printTest('printSampleReceipt');

  Future<SunmiDiagnosticResult> printSampleLumpReceipt() =>
      _printTest('printSampleLumpReceipt');

  Future<SunmiDiagnosticResult> printDemoReceipt(Map<String, Object?> fields) =>
      _printTest('printDemoReceipt', fields);

  Future<SunmiDiagnosticResult> openDemoPrintDialog(
    Map<String, Object?> fields,
  ) => _printTest('openDemoPrintDialog', fields);

  Future<Uint8List?> createDemoReceiptPdf(Map<String, Object?> fields) async {
    try {
      return await channel
          .invokeMethod<Uint8List>('createDemoReceiptPdf', fields)
          .timeout(timeout);
    } on MissingPluginException {
      return null;
    }
  }

  Future<SunmiDiagnosticResult> _printTest(
    String method, [
    Map<String, Object?>? fields,
  ]) async {
    try {
      final response = await channel
          .invokeMethod<Object?>(method, fields)
          .timeout(timeout);
      return switch (response) {
        'unavailable' => SunmiDiagnosticResult.unavailable,
        'busy' => SunmiDiagnosticResult.busy,
        'submitted' => SunmiDiagnosticResult.submitted,
        _ => SunmiDiagnosticResult.unknown,
      };
    } on MissingPluginException {
      return SunmiDiagnosticResult.unavailable;
    } on TimeoutException {
      // The native operation may still complete; never retry automatically.
      return SunmiDiagnosticResult.unknown;
    } on PlatformException {
      return SunmiDiagnosticResult.unknown;
    }
  }

  static const stagingReceiptEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_RECEIPT_PRINT',
  );

  Future<SunmiDiagnosticResult> printStagingReceipt(
    ConfirmedReceiptPayload payload,
  ) async {
    if (!stagingReceiptEnabled) return SunmiDiagnosticResult.unavailable;
    try {
      final response = await channel
          .invokeMethod<Object?>('printStagingReceipt', payload.fields)
          .timeout(timeout);
      return switch (response) {
        'unavailable' => SunmiDiagnosticResult.unavailable,
        'busy' => SunmiDiagnosticResult.busy,
        'submitted' => SunmiDiagnosticResult.submitted,
        _ => SunmiDiagnosticResult.unknown,
      };
    } on MissingPluginException {
      return SunmiDiagnosticResult.unavailable;
    } on TimeoutException {
      // The native operation may still complete; never retry automatically.
      return SunmiDiagnosticResult.unknown;
    } on PlatformException {
      return SunmiDiagnosticResult.unknown;
    }
  }

  Future<bool> isAvailable() async {
    try {
      final response = await channel
          .invokeMethod<Object?>('isAvailable')
          .timeout(timeout);
      return response is bool && response;
    } on TimeoutException {
      return false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
