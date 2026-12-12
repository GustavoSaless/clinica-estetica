import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const ink = Color(0xFF2B2326);
  static const primary = Color(0xFF8E5F6B);
  static const primarySoft = Color(0xFFF6EFF0);
  static const background = Colors.white;
  static const surface = Colors.white;
  static const muted = Color(0xFF8A7F82);
  static const line = Color(0xFFECE6E3);
  static const success = Color(0xFF4F7A5B);
  static const successSoft = Color(0xFFEDF4EF);
  static const warning = Color(0xFFA9772F);
  static const warningSoft = Color(0xFFFAF3E6);
  static const info = Color(0xFF4F6A85);
  static const infoSoft = Color(0xFFEEF2F7);
  static const danger = Color(0xFFB3261E);
  static const dangerSoft = Color(0xFFFBEDEC);
  static const neutralSoft = Color(0xFFF2F0EF);
}

TextStyle heading(double size, {Color color = AppColors.ink}) =>
    GoogleFonts.fraunces(fontSize: size, fontWeight: FontWeight.w500, color: color, height: 1.15);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.primary).copyWith(
    primary: AppColors.primary,
    onPrimary: Colors.white,
    surface: AppColors.surface,
    onSurface: AppColors.ink,
    outlineVariant: AppColors.line,
  );
  final radius = BorderRadius.circular(12);
  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c, width: w));

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    textTheme: GoogleFonts.interTextTheme()
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink),
    dividerColor: AppColors.line,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border(AppColors.line),
      enabledBorder: border(AppColors.line),
      focusedBorder: border(AppColors.primary, 1.5),
      errorBorder: border(Colors.red.shade300),
      labelStyle: const TextStyle(color: AppColors.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        side: const BorderSide(color: AppColors.line),
        foregroundColor: AppColors.ink,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
  );
}
