import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../domain/device_activation_code.dart';

class DeviceActivationScanScreen extends StatefulWidget {
  const DeviceActivationScanScreen({super.key});

  @override
  State<DeviceActivationScanScreen> createState() =>
      _DeviceActivationScanScreenState();
}

class _DeviceActivationScanScreenState
    extends State<DeviceActivationScanScreen> {
  final _scanner = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final _picker = ImagePicker();
  bool _finished = false;
  bool _importing = false;
  String? _message;

  void _accept(BarcodeCapture capture) {
    if (!mounted || _finished) return;
    final code = singleDeviceActivationCode(
      capture.barcodes.map((barcode) => barcode.rawValue),
    );
    if (code == null) return;
    _finished = true;
    Navigator.of(context).pop(code);
  }

  Future<void> _importImage() async {
    if (_importing || _finished) return;
    setState(() {
      _importing = true;
      _message = null;
    });
    try {
      if (_scanner.value.isRunning) await _scanner.stop();
      if (!mounted || _finished) return;
      final image = await _picker.pickImage(source: ImageSource.gallery);
      if (image == null || !mounted || _finished) return;
      final capture = await _scanner.analyzeImage(
        image.path,
        formats: const [BarcodeFormat.qrCode],
      );
      if (!mounted || _finished) return;
      if (capture != null) _accept(capture);
      if (mounted && !_finished) {
        setState(() => _message = 'اختَر صورة تحتوي رمز تفعيل واحد صالح.');
      }
    } catch (_) {
      if (mounted && !_finished) {
        setState(() => _message = 'تعذّرت قراءة الصورة.');
      }
    } finally {
      if (mounted && !_finished) {
        try {
          await _scanner.start();
        } catch (_) {
          // The scanner's error view gives the camera permission hint.
        }
        if (mounted && !_finished) setState(() => _importing = false);
      }
    }
  }

  @override
  void dispose() {
    unawaited(_scanner.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مسح رمز التفعيل')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: MobileScanner(
                    controller: _scanner,
                    onDetect: (capture) {
                      if (!_importing) _accept(capture);
                    },
                    errorBuilder: (context, error) => const Center(
                      child: Text(
                        'الكاميرا غير متاحة. اسمح بها من الإعدادات أو اختر صورة.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text('وجّه الكاميرا إلى رمز مولدتك الصادر من السوبر أدمن.'),
              if (_message != null) Text(_message!),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _importing ? null : _importImage,
                icon: const Icon(Icons.photo_outlined),
                label: Text(
                  _importing ? 'جاري قراءة الصورة' : 'استيراد من الصور',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
