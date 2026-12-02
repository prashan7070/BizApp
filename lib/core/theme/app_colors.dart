import 'package:flutter/material.dart';

/// Colours sampled from the reference design:
/// white screens, light-grey tiles, near-black cards and a lime accent.
class AppColors {
  AppColors._();

  static const bg = Color(0xFFFFFFFF);
  static const tile = Color(0xFFF1F2F4);
  static const line = Color(0xFFE3E6EA);
  static const ink = Color(0xFF0E0E10);
  static const inkSoft = Color(0xFF1D1E22);
  static const lime = Color(0xFF8DE63C);
  static const limeDeep = Color(0xFF3F7A2B);
  static const positive = Color(0xFF2FA34F);
  static const negative = Color(0xFFE5484D);
  static const warning = Color(0xFFE59A1B);
  static const muted = Color(0xFF7D838D);
  static const navActive = Color(0xFF1E8A3F);

  static const darkBg = Color(0xFF0E0E10);
  static const darkSurface = Color(0xFF17181C);
  static const darkTile = Color(0xFF1E2026);
  static const darkLine = Color(0xFF2C2F36);
  static const darkInk = Color(0xFFF5F6F8);
  static const darkMuted = Color(0xFF9AA0AA);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
}
