import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Mo Tsɔmi's palette (shared with the customer and rider apps), tuned for a
/// phone propped on a shop counter: darker ink so text holds up in a bright
/// shop, and one colour per order stage so a glance says what needs doing.
class AppColors {
  static const brand = Color(0xFFFF4B2B);

  /// Buttons and red text. The brand red is too light for white text or
  /// small type (about 3.4:1); this keeps the hue at about 4.8:1.
  static const brandInk = Color(0xFFCF3A1E);

  static const background = Color(0xFFF8F9FA);
  static const surface = Color(0xFFFFFFFF);
  static const raised = Color(0xFFF1F3F5);
  static const hairline = Color(0x1A000000);

  static const ink = Color(0xFF1F2426);
  static const inkSoft = Color(0xFF5B6569);

  // One colour per stage.
  static const incoming = brandInk;
  static const incomingTint = Color(0xFFFFEDE8);
  static const preparing = Color(0xFFB45309);
  static const preparingTint = Color(0xFFFFF4E0);
  static const ready = Color(0xFF047857);
  static const readyTint = Color(0xFFE3F5EE);
  static const closed = Color(0xFF6B7280);
  static const closedTint = Color(0xFFF1F2F4);

  static const caution = Color(0xFFB45309);

  /// Rating stars: warm enough to read as gold, dark enough on white.
  static const star = Color(0xFFD97706);
}

class AppRadius {
  static const double tag = 8;
  static const double control = 14;
  static const double card = 18;
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.brand,
      primary: AppColors.brandInk,
      surface: AppColors.surface,
    ),
    scaffoldBackgroundColor: AppColors.background,
  );
  // Read at arm's length: everything a step larger than a phone default.
  final text = GoogleFonts.figtreeTextTheme(base.textTheme).copyWith(
    headlineMedium: GoogleFonts.figtree(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.ink),
    titleLarge: GoogleFonts.figtree(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink),
    titleMedium: GoogleFonts.figtree(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink),
    bodyLarge: GoogleFonts.figtree(fontSize: 18, color: AppColors.ink),
    bodyMedium: GoogleFonts.figtree(fontSize: 16, color: AppColors.ink),
    bodySmall: GoogleFonts.figtree(fontSize: 14, color: AppColors.inkSoft),
    labelLarge: GoogleFonts.figtree(fontSize: 17, fontWeight: FontWeight.w700),
  // Figtree has no ɛ, ɔ or ŋ (the ɔ in "Mo Tsɔmi"): fall back to the
  // few-KB cut of Noto Sans in assets/fonts, not the phone's font.
  ).apply(fontFamilyFallback: const ['Figtree', 'GhanaLetters']);
  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.brandInk,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 56),
        textStyle: text.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.control)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.ink,
        minimumSize: const Size(64, 56),
        textStyle: text.labelLarge,
        side: const BorderSide(color: AppColors.hairline, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.control)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.brandInk, textStyle: text.labelLarge),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: const BorderSide(color: AppColors.hairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: const BorderSide(color: AppColors.hairline, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: const BorderSide(color: AppColors.brandInk, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.incomingTint,
      height: 72,
      labelTextStyle: WidgetStatePropertyAll(text.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dividerTheme: const DividerThemeData(color: AppColors.hairline, space: 1),
  );
}
