import 'package:flutter/material.dart';

/// Shared visual tokens. Keep financial and authorization rules outside here.
class MoldatkTheme {
  MoldatkTheme._();

  static const navy = Color(0xFF0B1F3B);
  static const gold = Color(0xFFF2B544);
  static const green = Color(0xFF10B981);
  static const red = Color(0xFFF43F5E);
  static const lightBackground = Color(0xFFF7F9FC);
  static const darkBackground = Color(0xFF081521);
  static const darkNavigation = Color(0xFF0C1427);
  static const darkMonitorSurface = Color(0xFF111C38);
  static const lightMonitorAccent = Color(0xFF996100);
  static const cashGradient = [Color(0xFF059669), Color(0xFF0F172A)];
  static const monthlyGradient = [navy, Color(0xFF142A45)];

  static ThemeData build(Brightness brightness) => ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: brightness == Brightness.dark
        ? darkBackground
        : lightBackground,
    appBarTheme: const AppBarTheme(
      backgroundColor: navy,
      foregroundColor: Colors.white,
    ),
    colorScheme: ColorScheme.fromSeed(
      seedColor: navy,
      brightness: brightness,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );
}
