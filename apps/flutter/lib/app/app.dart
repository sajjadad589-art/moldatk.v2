import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../features/auth/data/staging_config.dart';
import '../features/auth/presentation/staging_session_screen.dart';
import '../features/auth/presentation/live_readonly_screen.dart';
import '../features/bootstrap/presentation/bootstrap_screen.dart';
import '../features/bootstrap/presentation/offline_demo_screen.dart';

import 'moldatk_theme.dart';

class MoldatkApp extends ConsumerWidget {
  const MoldatkApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'مولدتك',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: MoldatkTheme.build(Brightness.light),
      darkTheme: MoldatkTheme.build(Brightness.dark),
      themeMode: ThemeMode.system,
      home: _home(ref.watch(appConfigProvider).environment),
    );
  }

  Widget _home(AppEnvironment environment) {
    if (environment == AppEnvironment.development &&
        const bool.fromEnvironment('ENABLE_OFFLINE_DEMO')) {
      return const OfflineDemoScreen();
    }
    if (environment == AppEnvironment.production &&
        StagingConfig.liveReadOnlyEnabled) {
      try {
        return LiveReadOnlyScreen(
          config: StagingConfig.liveReadOnlyFromBuild(),
        );
      } on FormatException {
        return const BootstrapScreen();
      }
    }
    if (environment != AppEnvironment.staging) {
      return const BootstrapScreen();
    }
    try {
      final config = StagingConfig.fromBuild();
      return StagingSessionScreen(config: config);
    } on FormatException {
      return const BootstrapScreen();
    }
  }
}
