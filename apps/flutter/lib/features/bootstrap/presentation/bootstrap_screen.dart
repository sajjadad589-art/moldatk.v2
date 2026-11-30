import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../printing/presentation/sunmi_diagnostic_panel.dart';
import 'local_demo_screen.dart';
import 'dashboard_demo_screen.dart';
import '../../admin/presentation/admin_demo_screen.dart';

/// Internal engineering screen, not a completed sign-in or production UI.
class BootstrapScreen extends ConsumerWidget {
  const BootstrapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    final environment = switch (config.environment) {
      AppEnvironment.development => 'التطوير',
      AppEnvironment.staging => 'الاختبار',
      AppEnvironment.production => 'الإنتاج',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('مولدتك')),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.bolt, size: 56),
                  const SizedBox(height: 16),
                  Text(
                    'تأسيس التطبيق',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text('البيئة: $environment'),
                  const SizedBox(height: 12),
                  Text(switch (config.environment) {
                    AppEnvironment.development =>
                      'نسخة هندسية داخلية. لا تتصل ببيانات المشتركين.',
                    AppEnvironment.staging =>
                      'إعدادات السيرفر التجريبي غير مكتملة أو غير صالحة.',
                    AppEnvironment.production =>
                      'الإطلاق الرسمي غير معتمد. الاتصال بالإنتاج معطل.',
                  }, textAlign: TextAlign.center),
                  if (config.environment == AppEnvironment.development) ...[
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const LocalDemoScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('تجربة التحصيل ببيانات وهمية'),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const DashboardDemoScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.dashboard_outlined),
                      label: const Text('معاينة الواجهة الرئيسية'),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AdminDemoScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.admin_panel_settings_outlined),
                      label: const Text('معاينة السوبر أدمن'),
                    ),
                    const SizedBox(height: 12),
                    const SunmiDiagnosticPanel(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
