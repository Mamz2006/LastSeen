import 'package:flutter/material.dart';

// ==========================================
// LASTSEEN - APPLICATION COLORS
// ==========================================
// Pusat penyimpanan warna aplikasi.
// Digunakan oleh Light Theme dan Dark Theme.
// ==========================================

class AppColors {
  const AppColors._();

  // ========================================
  // BRAND COLORS
  // ========================================

  static const Color primary = Color(0xFF4664F2);
  static const Color secondary = Color(0xFF704CF7);
  static const Color white = Colors.white;
  static const Color transparent = Colors.transparent;

  // ========================================
  // LIGHT MODE
  // ========================================

  static const Color lightBackground = Color(0xFFF5F7FC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightInk = Color(0xFF171C31);
  static const Color lightMuted = Color(0xFF8791AC);
  static const Color lightBorder = Color(0xFFE3E8F5);
  static const Color lightSelected = Color(0xFFE9EEFF);

  static const Color lightPrimary = Color(0xFF4664F2);
  static const Color lightSecondary = Color(0xFF704CF7);

  static const Color lightDisabled = Color(0xFF9DACF4);
  static const Color lightInactive = Color(0xFF9BA5BF);

  // ========================================
  // DARK MODE
  // ========================================

  static const Color darkBackground = Color(0xFF0F1322);
  static const Color darkSurface = Color(0xFF161B2E);
  static const Color darkInk = Color(0xFFF3F5FF);
  static const Color darkMuted = Color(0xFFA1AAC3);
  static const Color darkBorder = Color(0xFF28304A);
  static const Color darkSelected = Color(0xFF242D52);

  static const Color darkPrimary = Color(0xFF7B93FF);
  static const Color darkSecondary = Color(0xFFB3A0FF);

  static const Color darkDisabled = Color(0xFF394568);
  static const Color darkInactive = Color(0xFF7D87A6);

  // ========================================
  // LIGHT STATUS COLORS
  // ========================================

  static const Color lightSuccess = Color(0xFF15A879);
  static const Color lightSuccessBackground = Color(0xFFE5F8F3);

  static const Color lightWarning = Color(0xFFEC8C00);
  static const Color lightWarningBackground = Color(0xFFFFF3DF);

  static const Color lightError = Color(0xFFE73752);
  static const Color lightErrorBackground = Color(0xFFFFF0F2);

  static const Color lightInfo = Color(0xFF7E66D9);
  static const Color lightInfoBackground = Color(0xFFF1ECFF);

  static const Color lightLoading = Color(0xFF4365E8);
  static const Color lightLoadingBackground = Color(0xFFE9EEFF);

  // ========================================
  // DARK STATUS COLORS
  // ========================================

  static const Color darkSuccess = Color(0xFF55DDB0);
  static const Color darkSuccessBackground = Color(0xFF19382F);

  static const Color darkWarning = Color(0xFFFFC46B);
  static const Color darkWarningBackground = Color(0xFF3B3020);

  static const Color darkError = Color(0xFFFF91A5);
  static const Color darkErrorBackground = Color(0xFF3D2230);

  static const Color darkInfo = Color(0xFFB7A6FF);
  static const Color darkInfoBackground = Color(0xFF2D2548);

  static const Color darkLoading = Color(0xFF93A7FF);
  static const Color darkLoadingBackground = Color(0xFF242D52);

  // ========================================
  // SPLASH SCREEN COLORS
  // ========================================

  static const Color lightSplashTop = Color(0xFFF7F9FF);
  static const Color lightSplashBottom = Color(0xFFEEF2FF);

  static const Color darkSplashTop = Color(0xFF0F1322);
  static const Color darkSplashBottom = Color(0xFF161B2E);

  // ========================================
  // LASTSEEN PRIMARY GRADIENT
  // ========================================

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF4265F0),
      Color(0xFF5654F2),
      Color(0xFF7448F8),
    ],
  );

  // ========================================
  // LIGHT SPLASH GRADIENT
  // ========================================

  static const LinearGradient lightSplashGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      lightSplashTop,
      lightSplashBottom,
    ],
  );

  // ========================================
  // DARK SPLASH GRADIENT
  // ========================================

  static const LinearGradient darkSplashGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      darkSplashTop,
      darkSplashBottom,
    ],
  );
}
