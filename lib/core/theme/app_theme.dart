import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'color_tokens.dart';

// Keep AppColors as a compat shim pointing at dark tokens
// New code should use context.colors instead
class AppColors {
  static const background = Color(0xFF0B1220);
  static const surface = Color(0xFF121B2E);
  static const surfaceElevated = Color(0xFF1A2540);
  static const border = Color(0xFF1F3052);
  static const textPrimary = Color(0xFFEAF2FF);
  static const textSecondary = Color(0xFF8899BB);
  static const textMuted = Color(0xFF6F7D96);
  static const regulate = Color(0xFF6FD3C0);
  static const regulateSubtle = Color(0xFF0D2830);
  static const focus = Color(0xFFA89BFF);
  static const focusSubtle = Color(0xFF1A1535);
  static const momentum = Color(0xFFFF8F7A);
  static const momentumSubtle = Color(0xFF2D1510);
}

class AppTheme {
  static ThemeData get dark => _build(Brightness.dark, ColorTokens.dark);
  static ThemeData get light => _build(Brightness.light, ColorTokens.light);

  static ThemeData _build(Brightness brightness, ColorTokens c) {
    // Every Material style (buttons, AppBar titles, dialogs, pickers…) gets
    // Plus Jakarta Sans, not only the handful customised below; unset styles
    // used to fall back to Roboto. Colours come from the M3 defaults for this
    // brightness, then the app's own overrides are layered on top.
    final m3 = ThemeData(useMaterial3: true, brightness: brightness);
    final base = m3.textTheme.apply(
      bodyColor: c.textPrimary,
      displayColor: c.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: c.background,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: c.regulate,
        onPrimary: c.onRegulate,
        secondary: c.focus,
        onSecondary: c.onFocus,
        error: const Color(0xFFFF6B6B),
        onError: Colors.white,
        surface: c.surface,
        onSurface: c.textPrimary,
      ),
      extensions: [c],
      // Wrapping the merged theme (rather than copyWith on a Jakarta style)
      // picks the font file that matches each style's final weight.
      textTheme: GoogleFonts.plusJakartaSansTextTheme(base.merge(TextTheme(
        displayLarge: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w300,
          color: c.textPrimary,
          letterSpacing: -0.5,
        ),
        headlineMedium: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: c.textPrimary,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: c.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          color: c.textSecondary,
          height: 1.55,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: c.textSecondary,
          height: 1.5,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: c.textSecondary,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: c.textMuted,
          letterSpacing: 0.8,
        ),
      ))),
      primaryTextTheme: GoogleFonts.plusJakartaSansTextTheme(m3.primaryTextTheme),
      bottomSheetTheme: BottomSheetThemeData(
        // Resolved from the live theme every build, so an open sheet follows
        // a light/dark switch (call sites no longer pin a colour at push time).
        backgroundColor: c.surface,
        modalBackgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surfaceElevated,
        hintStyle: TextStyle(color: c.textMuted, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c.regulate, width: 1.5),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          side: BorderSide(color: c.border),
          foregroundColor: c.textSecondary,
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }
}
