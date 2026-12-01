import 'package:flutter/material.dart';

import 'light_theme.dart';
import 'dark_theme.dart';

// ==========================================
// LASTSEEN - APPLICATION THEME
// ==========================================
// Pusat pengelolaan tema aplikasi LastSeen.
//
// - Light Mode
// - Dark Mode
// - Global Theme
// - Theme Animation
// ==========================================

class AppTheme {
  const AppTheme._();

  // ========================================
  // LIGHT MODE
  // ========================================

  static ThemeData get light => LightTheme.theme;

  // ========================================
  // DARK MODE
  // ========================================

  static ThemeData get dark => DarkTheme.theme;

  // ========================================
  // THEME ANIMATION
  // ========================================

  static const Duration animationDuration = Duration(
    milliseconds: 250,
  );

  static const Curve animationCurve = Curves.easeInOut;

  // ========================================
  // DEFAULT THEME MODE
  // ========================================

  static const ThemeMode defaultThemeMode = ThemeMode.light;

  // ========================================
  // GET THEME MODE
  // ========================================

  static ThemeMode getThemeMode(bool isDark) {
    return isDark ? ThemeMode.dark : ThemeMode.light;
  }

  // ========================================
  // CHECK ACTIVE THEME
  // ========================================

  static bool isDark(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark;
  }

  static bool isLight(BuildContext context) {
    return Theme.of(context).brightness == Brightness.light;
  }
}
