import 'package:flutter/material.dart';

/// Humble's look: warm paper, espresso ink, a single burnt-orange accent.
/// deliberate opposite of a neon glass app — quiet, confident, soft edges.
abstract final class H {
  static const paper = Color(0xFFFAF5EF);
  static const card = Color(0xFFFFFDF9);
  static const ink = Color(0xFF26201B);
  static const inkSoft = Color(0xFF6E635A);
  static const accent = Color(0xFFB84E18);
  static const accentDeep = Color(0xFF96400F);
  static const sage = Color(0xFF7A8B6F);
  static const sand = Color(0xFFEADFD2);
  static const accentSoft = Color(0xFFF8E6DA);

  static const darkPaper = Color(0xFF1B1613);
  static const darkCard = Color(0xFF272019);
  static const darkInk = Color(0xFFF4EDE5);
  static const darkInkSoft = Color(0xFFA79B8F);

  static const r = 22.0;
  static const s1 = 6.0;
  static const s2 = 10.0;
  static const s3 = 16.0;
  static const s4 = 22.0;
  static const s5 = 32.0;
}

ThemeData humbleTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final paper = dark ? H.darkPaper : H.paper;
  final card = dark ? H.darkCard : H.card;
  final ink = dark ? H.darkInk : H.ink;
  final inkSoft = dark ? H.darkInkSoft : H.inkSoft;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: H.accent,
    onPrimary: Colors.white,
    secondary: H.sage,
    onSecondary: Colors.white,
    error: const Color(0xFFB3382C),
    onError: Colors.white,
    surface: card,
    onSurface: ink,
    surfaceContainerHighest: dark ? const Color(0xFF322A21) : H.sand,
    outline: inkSoft.withValues(alpha: 0.4),
  );

  final serif = TextStyle(fontFamily: 'Georgia', color: ink, height: 1.15);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: paper,
    textTheme: TextTheme(
      displaySmall: serif.copyWith(fontSize: 34, fontWeight: FontWeight.w700),
      headlineMedium: serif.copyWith(fontSize: 26, fontWeight: FontWeight.w700),
      titleLarge: serif.copyWith(fontSize: 21, fontWeight: FontWeight.w600),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      bodyLarge: TextStyle(fontSize: 16, color: ink, height: 1.4),
      bodyMedium: TextStyle(fontSize: 14.5, color: ink, height: 1.4),
      bodySmall: TextStyle(fontSize: 12.5, color: inkSoft, height: 1.35),
      labelLarge: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      labelSmall: TextStyle(
        fontSize: 11,
        color: inkSoft,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: paper,
      foregroundColor: ink,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: serif.copyWith(fontSize: 24, fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(H.r),
        side: BorderSide(color: ink.withValues(alpha: dark ? 0.14 : 0.08)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: H.accent,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(H.r)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        minimumSize: const Size.fromHeight(50),
        side: BorderSide(color: ink.withValues(alpha: 0.25)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(H.r)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: H.s3,
        vertical: H.s3,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: ink.withValues(alpha: 0.15)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: ink.withValues(alpha: 0.15)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: H.accent, width: 1.6),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: dark ? const Color(0xFF322A21) : H.accentSoft,
      side: BorderSide.none,
      labelStyle: TextStyle(color: ink, fontSize: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    ),
    dividerTheme: DividerThemeData(
      color: ink.withValues(alpha: 0.08),
      thickness: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: ink,
      contentTextStyle: TextStyle(color: paper),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
