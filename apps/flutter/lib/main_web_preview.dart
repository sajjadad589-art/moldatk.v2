import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app/moldatk_theme.dart';
import 'features/bootstrap/presentation/offline_demo_screen.dart';

void main() => runApp(const MoldatkWebPreview());

/// Isolated UI preview. Deliberately does not import live session gateways,
/// native SQLite, or device authentication.
class MoldatkWebPreview extends StatelessWidget {
  const MoldatkWebPreview({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مولدتك',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: MoldatkTheme.build(Brightness.light),
      darkTheme: MoldatkTheme.build(Brightness.dark),
      themeMode: ThemeMode.system,
      home: const OfflineDemoScreen(showAccountChooser: true),
    );
  }
}
