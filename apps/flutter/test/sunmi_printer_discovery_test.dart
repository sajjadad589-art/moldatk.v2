import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/printing/data/sunmi_printer_discovery.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, null);
  });

  test('native service availability is reported without printing', () async {
    messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, (
      call,
    ) async {
      expect(call.method, 'isAvailable');
      return true;
    });
    expect(await const SunmiPrinterDiscovery().isAvailable(), isTrue);
  });

  test(
    'receipt PDF is returned independently of the printer service',
    () async {
      final pdf = Uint8List.fromList('%PDF'.codeUnits);
      messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, (
        call,
      ) async {
        expect(call.method, 'createDemoReceiptPdf');
        expect(call.arguments, {
          'rows': [
            ['رقم الوصل', 'DEMO-1'],
          ],
        });
        return pdf;
      });
      final result = await const SunmiPrinterDiscovery().createDemoReceiptPdf({
        'rows': [
          ['رقم الوصل', 'DEMO-1'],
        ],
      });
      expect(result, orderedEquals(pdf));
    },
  );

  test('diagnostic submission is not proof of paper output', () async {
    messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, (
      call,
    ) async {
      expect(call.method, 'printDiagnostic');
      expect(call.arguments, isNull);
      return 'submitted';
    });
    expect(
      await const SunmiPrinterDiscovery().printDiagnostic(),
      SunmiDiagnosticResult.submitted,
    );
  });

  test('unknown diagnostic outcome is never retried automatically', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, (
      _,
    ) async {
      calls++;
      throw PlatformException(code: 'connection_lost');
    });
    expect(
      await const SunmiPrinterDiscovery().printDiagnostic(),
      SunmiDiagnosticResult.unknown,
    );
    expect(calls, 1);
  });

  test('unavailable or unsupported device is not a print success', () async {
    messenger.setMockMethodCallHandler(
      SunmiPrinterDiscovery.channel,
      (_) async => false,
    );
    expect(await const SunmiPrinterDiscovery().isAvailable(), isFalse);
    messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, (
      _,
    ) async {
      throw PlatformException(code: 'unavailable');
    });
    expect(await const SunmiPrinterDiscovery().isAvailable(), isFalse);
  });

  test('stalled native diagnostic times out without retry', () async {
    final pending = Completer<Object?>();
    var calls = 0;
    messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, (
      call,
    ) async {
      expect(call.method, 'printDiagnostic');
      calls++;
      return pending.future;
    });
    const printer = SunmiPrinterDiscovery(timeout: Duration(milliseconds: 10));
    try {
      expect(await printer.printDiagnostic(), SunmiDiagnosticResult.unknown);
      expect(calls, 1);
    } finally {
      pending.complete('submitted');
    }
  });

  test('malformed native replies fail closed without retry', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, (
      _,
    ) async {
      calls++;
      return 1;
    });
    const printer = SunmiPrinterDiscovery();
    expect(await printer.isAvailable(), isFalse);
    expect(await printer.printDiagnostic(), SunmiDiagnosticResult.unknown);
    expect(calls, 2);
  });

  test('stalled availability check fails closed', () async {
    final pending = Completer<Object?>();
    messenger.setMockMethodCallHandler(
      SunmiPrinterDiscovery.channel,
      (_) async => pending.future,
    );
    const printer = SunmiPrinterDiscovery(timeout: Duration(milliseconds: 10));
    try {
      expect(await printer.isAvailable(), isFalse);
    } finally {
      pending.complete(true);
    }
  });

  test('sample receipt sends no customer data or payment command', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, (
      call,
    ) async {
      calls++;
      expect(call.method, 'printSampleReceipt');
      expect(call.arguments, isNull);
      return 'submitted';
    });
    expect(
      await const SunmiPrinterDiscovery().printSampleReceipt(),
      SunmiDiagnosticResult.submitted,
    );
    expect(calls, 1);
  });

  test('lump sample sends no real financial data', () async {
    messenger.setMockMethodCallHandler(SunmiPrinterDiscovery.channel, (
      call,
    ) async {
      expect(call.method, 'printSampleLumpReceipt');
      expect(call.arguments, isNull);
      return 'submitted';
    });
    expect(
      await const SunmiPrinterDiscovery().printSampleLumpReceipt(),
      SunmiDiagnosticResult.submitted,
    );
  });
}
