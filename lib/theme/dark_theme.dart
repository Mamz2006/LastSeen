import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'theme_extensions.dart';

// ==========================================
// LASTSEEN - DARK THEME
// ==========================================
// Konfigurasi tema gelap aplikasi LastSeen.
// Seluruh warna berasal dari AppThemeColors.
// ==========================================

class DarkTheme {
  const DarkTheme._();

  static final ThemeData theme = _buildTheme();

  static ThemeData _buildTheme() {
    const colors = AppThemeColors.dark;

    // ======================================
    // COLOR SCHEME
    // ======================================

    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: colors.primary,
      onPrimary: colors.background,
      secondary: colors.secondary,
      onSecondary: colors.background,
      surface: colors.surface,
      onSurface: colors.ink,
      onSurfaceVariant: colors.muted,
      primaryContainer: colors.selected,
      onPrimaryContainer: colors.primary,
      outline: colors.border,
      outlineVariant: colors.border,
      error: colors.error,
      onError: colors.background,
      errorContainer: colors.errorBackground,
      onErrorContainer: colors.error,
    );

    // ======================================
    // BASE THEME
    // ======================================

    final baseTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,

      // FONT UTAMA LASTSEEN

      fontFamily: 'Inter',

      // WARNA GLOBAL

      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.background,
      canvasColor: colors.surface,
      cardColor: colors.surface,
      dividerColor: colors.border,

      // THEME EXTENSION

      extensions: const <ThemeExtension<dynamic>>[
        AppThemeColors.dark,
      ],
    );

    return baseTheme.copyWith(
      // ====================================
      // TEXT THEME
      // ====================================

      textTheme: baseTheme.textTheme.apply(
        bodyColor: colors.ink,
        displayColor: colors.ink,
      ),

      // ====================================
      // APP BAR
      // ====================================

      appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        foregroundColor: colors.ink,
        surfaceTintColor: colors.transparent,
      ),

      // ====================================
      // ICON THEME
      // ====================================

      iconTheme: IconThemeData(
        color: colors.ink,
      ),

      // ====================================
      // CARD THEME
      // ====================================

      cardTheme: CardThemeData(
        color: colors.surface,
        surfaceTintColor: colors.transparent,
      ),

      // ====================================
      // DIALOG THEME
      // ====================================

      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: colors.transparent,
      ),

      // ====================================
      // BOTTOM SHEET THEME
      // ====================================

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        modalBackgroundColor: colors.surface,
        surfaceTintColor: colors.transparent,
      ),

      // ====================================
      // POPUP MENU THEME
      // ====================================

      popupMenuTheme: PopupMenuThemeData(
        color: colors.surface,
        surfaceTintColor: colors.transparent,
      ),

      // ====================================
      // INPUT THEME
      // ====================================

      inputDecorationTheme: InputDecorationTheme(
        fillColor: colors.surface,
        hintStyle: TextStyle(
          color: colors.muted,
        ),
        labelStyle: TextStyle(
          color: colors.muted,
        ),
        prefixIconColor: colors.muted,
        suffixIconColor: colors.muted,
      ),

      // ====================================
      // TEXT SELECTION THEME
      // ====================================

      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.primary,
        selectionColor: colors.selected,
        selectionHandleColor: colors.primary,
      ),

      // ====================================
      // DIVIDER THEME
      // ====================================

      dividerTheme: DividerThemeData(
        color: colors.border,
      ),

      // ====================================
      // BOTTOM NAVIGATION THEME
      // ====================================

      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: colors.surface,
        selectedItemColor: colors.primary,
        unselectedItemColor: colors.inactive,
      ),

      // ====================================
      // LOADING INDICATOR
      // ====================================

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
      ),

      // ====================================
      // SNACKBAR THEME
      // ====================================

      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.border,
        contentTextStyle: TextStyle(
          color: colors.ink,
          fontFamily: 'Inter',
        ),
      ),
    );
  }
}
