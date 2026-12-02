import 'package:flutter/material.dart';

/// Shared visual tokens. Keep financial and authorization rules outside here.
class MoldatkTheme {
  MoldatkTheme._();

  static const navy = Color(0xFF0B1F3B);
  static const gold = Color(0xFFF2B544);
  static const green = Color(0xFF10B981);
  static const collectionGreen = Color(0xFF08734E);
  static const red = Color(0xFFF43F5E);
  static const blue = Color(0xFF2563EB);
  static const cyan = Color(0xFF0891B2);
  static const lightBorder = Color(0xFFE2E8F0);
  static const lightBackground = Color(0xFFF7F9FC);
  static const darkBackground = Color(0xFF081521);
  static const darkNavigation = Color(0xFF0C1427);
  static const darkMonitorSurface = Color(0xFF111C38);
  static const lightMonitorAccent = Color(0xFF996100);
  static const cashGradient = [Color(0xFF059669), Color(0xFF0F172A)];
  static const monthlyGradient = [navy, Color(0xFF142A45)];
  static const menuRadius = BorderRadius.all(Radius.circular(16));

  static ThemeData build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: navy, brightness: brightness)
        .copyWith(
          primary: dark ? const Color(0xFFAEC7FF) : navy,
          onPrimary: dark ? navy : Colors.white,
          surface: dark ? darkMonitorSurface : Colors.white,
          onSurface: dark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
          outlineVariant: dark ? const Color(0xFF253656) : lightBorder,
        );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: scheme.outlineVariant),
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Cairo',
      scaffoldBackgroundColor: dark ? darkBackground : lightBackground,
      colorScheme: scheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: blue, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: scheme.surface,
          side: BorderSide(color: scheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}
