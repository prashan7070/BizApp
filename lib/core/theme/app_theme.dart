import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// App-wide typography helpers:
/// - DM Sans for body text, labels, buttons, dates, and supporting info.
/// - Manrope for headings, prices, statistics, and prominent numbers.
class AppTypography {
  AppTypography._();

  static double _tightTracking(double fontSize) {
    if (fontSize >= 26) return -0.6;
    if (fontSize >= 20) return -0.4;
    if (fontSize >= 16) return -0.25;
    return -0.15;
  }

  /// Manrope for headings with clean, slightly tight letter spacing.
  static TextStyle heading({
    double fontSize = 18,
    FontWeight fontWeight = FontWeight.w700,
    Color? color,
    double? height,
  }) {
    return GoogleFonts.manrope(
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: _tightTracking(fontSize),
      color: color,
      height: height,
    );
  }

  /// Manrope with tabular figures for prices, statistics, and prominent numbers.
  static TextStyle number({
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w700,
    Color? color,
    double? height,
  }) {
    return GoogleFonts.manrope(
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: _tightTracking(fontSize),
      fontFeatures: const [FontFeature.tabularFigures()],
      color: color,
      height: height,
    );
  }
}

TextTheme _buildTextTheme(TextTheme baseText, Color inkColor) {
  final dmSans = GoogleFonts.dmSansTextTheme(baseText).apply(
    bodyColor: inkColor,
    displayColor: inkColor,
  );

  return dmSans.copyWith(
    displayLarge: GoogleFonts.manrope(
      textStyle: dmSans.displayLarge,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.8,
    ),
    displayMedium: GoogleFonts.manrope(
      textStyle: dmSans.displayMedium,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.7,
    ),
    displaySmall: GoogleFonts.manrope(
      textStyle: dmSans.displaySmall,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.6,
    ),
    headlineLarge: GoogleFonts.manrope(
      textStyle: dmSans.headlineLarge,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
    ),
    headlineMedium: GoogleFonts.manrope(
      textStyle: dmSans.headlineMedium,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.45,
    ),
    headlineSmall: GoogleFonts.manrope(
      textStyle: dmSans.headlineSmall,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.35,
    ),
    titleLarge: GoogleFonts.manrope(
      textStyle: dmSans.titleLarge,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
    ),
    titleMedium: GoogleFonts.manrope(
      textStyle: dmSans.titleMedium,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
    ),
    titleSmall: dmSans.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    labelLarge: dmSans.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.ink,
    brightness: Brightness.light,
  ).copyWith(
    primary: AppColors.ink,
    onPrimary: Colors.white,
    secondary: AppColors.lime,
    onSecondary: AppColors.ink,
    surface: AppColors.bg,
    error: AppColors.negative,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
  );

  final text = _buildTextTheme(base.textTheme, AppColors.ink);

  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c),
      );

  return base.copyWith(
    textTheme: text,
    splashFactory: InkRipple.splashFactory,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.tile,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(Colors.transparent),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(AppColors.ink),
      errorBorder: border(AppColors.negative),
      focusedErrorBorder: border(AppColors.negative),
      labelStyle: const TextStyle(color: AppColors.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.ink,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.ink,
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        side: const BorderSide(color: AppColors.line),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.bg,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.ink
            : AppColors.line,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
  );
}

ThemeData buildDarkAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.lime,
    brightness: Brightness.dark,
  ).copyWith(
    primary: AppColors.lime,
    onPrimary: AppColors.ink,
    secondary: AppColors.lime,
    onSecondary: AppColors.ink,
    surface: AppColors.darkBg,
    onSurface: AppColors.darkInk,
    error: AppColors.negative,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.darkBg,
  );

  final text = _buildTextTheme(base.textTheme, AppColors.darkInk);

  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c),
      );

  return base.copyWith(
    textTheme: text,
    splashFactory: InkRipple.splashFactory,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.darkTile,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(Colors.transparent),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(AppColors.lime),
      errorBorder: border(AppColors.negative),
      focusedErrorBorder: border(AppColors.negative),
      labelStyle: const TextStyle(color: AppColors.darkMuted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.lime,
        foregroundColor: AppColors.ink,
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.darkInk,
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        side: const BorderSide(color: AppColors.darkLine),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.darkTile,
      contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.darkInk),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.darkSurface,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.darkSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.ink
            : Colors.white,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.lime
            : AppColors.darkLine,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
  );
}
