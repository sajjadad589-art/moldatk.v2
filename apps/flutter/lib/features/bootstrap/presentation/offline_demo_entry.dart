import 'dart:io';

import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import '../../auth/data/secure_session_store.dart';
import '../../auth/presentation/legacy_login_screen.dart' show MoldatkMark;
import 'offline_connection_button.dart';
import 'offline_demo_screen.dart';

/// Optional device lock for the local preview. Server authentication has its
/// own session and never reads this preference.
class OfflineDemoEntry extends StatefulWidget {
  const OfflineDemoEntry({super.key});

  @override
  State<OfflineDemoEntry> createState() => _OfflineDemoEntryState();
}

class _OfflineDemoEntryState extends State<OfflineDemoEntry> {
  static const _key = 'moldatk.demo.biometric-lock.v1';
  static const _storage = PlatformSecretStorage();
  final _auth = LocalAuthentication();
  bool? _enabled;
  bool _unlocked = false;
  bool _working = false;
  String? _message;

  bool get _supportsBiometrics => Platform.isAndroid || Platform.isIOS;

  @override
  void initState() {
    super.initState();
    if (_supportsBiometrics) {
      _load();
    } else {
      _enabled = false;
    }
  }

  Future<void> _load() async {
    setState(() => _message = null);
    try {
      final stored = await _storage.read(_key);
      if (stored != null && stored != 'enabled') {
        throw const FormatException('Invalid local biometric setting');
      }
      if (mounted) setState(() => _enabled = stored == 'enabled');
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر قراءة حماية الجهاز. أعد المحاولة.');
      }
    }
  }

  Future<bool> _authenticate() async {
    if ((await _auth.getAvailableBiometrics()).isEmpty) {
      throw StateError('No biometrics enrolled');
    }
    return _auth.authenticate(
      localizedReason: 'تحقق من هويتك لفتح تجربة مولدتك على هذا الجهاز',
      biometricOnly: true,
    );
  }

  Future<void> _configure(bool enabled) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      if (!await _authenticate()) return;
      if (enabled) {
        await _storage.write(_key, 'enabled');
      } else {
        await _storage.delete(_key);
      }
      if (mounted) {
        setState(() {
          _enabled = enabled;
          _unlocked = true;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذر استخدام البصمة. تحقق من تسجيلها في إعدادات الجهاز.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _unlock() async {
    setState(() {
      _working = true;
      _message = null;
    });
    try {
      final accepted = await _authenticate();
      if (mounted) setState(() => _unlocked = accepted);
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر التحقق بالبصمة. جرّب مرة ثانية.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_enabled == false || _unlocked) {
      return OfflineDemoScreen(
        showAccountChooser: true,
        biometricEnabled: _enabled == true,
        onConfigureBiometrics: _supportsBiometrics ? _configure : null,
        onLock: _enabled == true && !_working
            ? () => setState(() => _unlocked = false)
            : null,
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('مولدتك 4'),
        actions: const [OfflineConnectionButton()],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const MoldatkMark(),
              const SizedBox(height: 20),
              if (_enabled == null && _message == null)
                const CircularProgressIndicator()
              else ...[
                if (_message != null)
                  Text(_message!, textAlign: TextAlign.center),
                const SizedBox(height: 10),
                FilledButton.icon(
                  icon: Icon(
                    _enabled == true ? Icons.fingerprint : Icons.refresh,
                  ),
                  onPressed: _working
                      ? null
                      : (_enabled == true ? _unlock : _load),
                  label: Text(
                    _enabled == true ? 'فتح التجربة بالبصمة' : 'إعادة المحاولة',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
