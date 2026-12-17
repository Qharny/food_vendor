import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Mo Tsɔmi's palette (shared with the customer and rider apps): lagoon ink
/// on salt, red-orange for what you tap. Tuned for a phone propped on a shop
/// counter, with one colour per order stage so a glance says what to do.
class AppColors {
  static const brand = Color(0xFFFF4B2B);

  /// Buttons and red text: the brand's ember. The red-orange is too light
  /// for white text or small type (about 3.4:1); this holds about 5:1.
  static const brandInk = Color(0xFFC8341A);

  /// Lagoon: the brand's deep ground, used for all text here.
  static const lagoon = Color(0xFF123A3A);

  static const background = Color(0xFFF4EFE6); // Salt
  static const surface = Color(0xFFFFFFFF);
  static const raised = Color(0xFFEDE6DA);
  static const hairline = Color(0x1A000000);

  static const ink = lagoon;
  static const inkSoft = Color(0xFF3E5E5C);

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
  final text = GoogleFonts.sourceSans3TextTheme(base.textTheme).copyWith(
    headlineMedium: GoogleFonts.notoSerif(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.ink),
    titleLarge: GoogleFonts.notoSerif(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink),
    titleMedium: GoogleFonts.sourceSans3(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink),
    bodyLarge: GoogleFonts.sourceSans3(fontSize: 18, color: AppColors.ink),
    bodyMedium: GoogleFonts.sourceSans3(fontSize: 16, color: AppColors.ink),
    bodySmall: GoogleFonts.sourceSans3(fontSize: 14, color: AppColors.inkSoft),
    labelLarge: GoogleFonts.sourceSans3(fontSize: 17, fontWeight: FontWeight.w700),
  // Headings in Noto Serif, the rest in Source Sans 3. Both have ɛ, ɔ and ŋ;
  // the few-KB cut of Noto Sans in assets/fonts stays as a fallback.
  ).apply(fontFamilyFallback: const ['Source Sans 3', 'GhanaLetters']);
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
