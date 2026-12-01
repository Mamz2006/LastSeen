import 'package:flutter/material.dart';
import 'app_colors.dart';

// ==========================================
// LASTSEEN - THEME EXTENSIONS
// ==========================================
// Menghubungkan palet warna dengan tema aktif.
// Mendukung Light Mode dan Dark Mode.
// ==========================================

class AppThemeColors extends ThemeExtension<AppThemeColors> {
  const AppThemeColors({
    required this.background,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.border,
    required this.selected,
    required this.primary,
    required this.secondary,
    required this.disabled,
    required this.inactive,
    required this.success,
    required this.successBackground,
    required this.warning,
    required this.warningBackground,
    required this.error,
    required this.errorBackground,
    required this.info,
    required this.infoBackground,
    required this.loading,
    required this.loadingBackground,
    required this.splashTop,
    required this.splashBottom,
  });

  // ========================================
  // WARNA DASAR
  // ========================================

  final Color background;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color border;
  final Color selected;

  final Color primary;
  final Color secondary;

  final Color disabled;
  final Color inactive;

  // ========================================
  // WARNA STATUS
  // ========================================

  final Color success;
  final Color successBackground;

  final Color warning;
  final Color warningBackground;

  final Color error;
  final Color errorBackground;

  final Color info;
  final Color infoBackground;

  final Color loading;
  final Color loadingBackground;

  // ========================================
  // WARNA SPLASH SCREEN
  // ========================================

  final Color splashTop;
  final Color splashBottom;

  // ========================================
  // WARNA BRAND TETAP
  // ========================================

  Color get brandPrimary => AppColors.primary;

  Color get brandSecondary => AppColors.secondary;

  Color get white => AppColors.white;

  Color get transparent => AppColors.transparent;

  // ========================================
  // GRADIENT
  // ========================================

  LinearGradient get primaryGradient => AppColors.primaryGradient;

  LinearGradient get splashGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          splashTop,
          splashBottom,
        ],
      );

  // ========================================
  // LIGHT MODE
  // ========================================

  static const AppThemeColors light = AppThemeColors(
    background: AppColors.lightBackground,
    surface: AppColors.lightSurface,
    ink: AppColors.lightInk,
    muted: AppColors.lightMuted,
    border: AppColors.lightBorder,
    selected: AppColors.lightSelected,
    primary: AppColors.lightPrimary,
    secondary: AppColors.lightSecondary,
    disabled: AppColors.lightDisabled,
    inactive: AppColors.lightInactive,
    success: AppColors.lightSuccess,
    successBackground: AppColors.lightSuccessBackground,
    warning: AppColors.lightWarning,
    warningBackground: AppColors.lightWarningBackground,
    error: AppColors.lightError,
    errorBackground: AppColors.lightErrorBackground,
    info: AppColors.lightInfo,
    infoBackground: AppColors.lightInfoBackground,
    loading: AppColors.lightLoading,
    loadingBackground: AppColors.lightLoadingBackground,
    splashTop: AppColors.lightSplashTop,
    splashBottom: AppColors.lightSplashBottom,
  );

  // ========================================
  // DARK MODE
  // ========================================

  static const AppThemeColors dark = AppThemeColors(
    background: AppColors.darkBackground,
    surface: AppColors.darkSurface,
    ink: AppColors.darkInk,
    muted: AppColors.darkMuted,
    border: AppColors.darkBorder,
    selected: AppColors.darkSelected,
    primary: AppColors.darkPrimary,
    secondary: AppColors.darkSecondary,
    disabled: AppColors.darkDisabled,
    inactive: AppColors.darkInactive,
    success: AppColors.darkSuccess,
    successBackground: AppColors.darkSuccessBackground,
    warning: AppColors.darkWarning,
    warningBackground: AppColors.darkWarningBackground,
    error: AppColors.darkError,
    errorBackground: AppColors.darkErrorBackground,
    info: AppColors.darkInfo,
    infoBackground: AppColors.darkInfoBackground,
    loading: AppColors.darkLoading,
    loadingBackground: AppColors.darkLoadingBackground,
    splashTop: AppColors.darkSplashTop,
    splashBottom: AppColors.darkSplashBottom,
  );

  // ========================================
  // COPY WITH
  // ========================================

  @override
  AppThemeColors copyWith({
    Color? background,
    Color? surface,
    Color? ink,
    Color? muted,
    Color? border,
    Color? selected,
    Color? primary,
    Color? secondary,
    Color? disabled,
    Color? inactive,
    Color? success,
    Color? successBackground,
    Color? warning,
    Color? warningBackground,
    Color? error,
    Color? errorBackground,
    Color? info,
    Color? infoBackground,
    Color? loading,
    Color? loadingBackground,
    Color? splashTop,
    Color? splashBottom,
  }) {
    return AppThemeColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      border: border ?? this.border,
      selected: selected ?? this.selected,
      primary: primary ?? this.primary,
      secondary: secondary ?? this.secondary,
      disabled: disabled ?? this.disabled,
      inactive: inactive ?? this.inactive,
      success: success ?? this.success,
      successBackground: successBackground ?? this.successBackground,
      warning: warning ?? this.warning,
      warningBackground: warningBackground ?? this.warningBackground,
      error: error ?? this.error,
      errorBackground: errorBackground ?? this.errorBackground,
      info: info ?? this.info,
      infoBackground: infoBackground ?? this.infoBackground,
      loading: loading ?? this.loading,
      loadingBackground: loadingBackground ?? this.loadingBackground,
      splashTop: splashTop ?? this.splashTop,
      splashBottom: splashBottom ?? this.splashBottom,
    );
  }

  // ========================================
  // ANIMASI PERUBAHAN TEMA
  // ========================================

  @override
  AppThemeColors lerp(
    covariant AppThemeColors? other,
    double t,
  ) {
    if (other == null) return this;

    return AppThemeColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      border: Color.lerp(border, other.border, t)!,
      selected: Color.lerp(selected, other.selected, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      disabled: Color.lerp(disabled, other.disabled, t)!,
      inactive: Color.lerp(inactive, other.inactive, t)!,
      success: Color.lerp(success, other.success, t)!,
      successBackground: Color.lerp(
        successBackground,
        other.successBackground,
        t,
      )!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningBackground: Color.lerp(
        warningBackground,
        other.warningBackground,
        t,
      )!,
      error: Color.lerp(error, other.error, t)!,
      errorBackground: Color.lerp(
        errorBackground,
        other.errorBackground,
        t,
      )!,
      info: Color.lerp(info, other.info, t)!,
      infoBackground: Color.lerp(
        infoBackground,
        other.infoBackground,
        t,
      )!,
      loading: Color.lerp(loading, other.loading, t)!,
      loadingBackground: Color.lerp(
        loadingBackground,
        other.loadingBackground,
        t,
      )!,
      splashTop: Color.lerp(splashTop, other.splashTop, t)!,
      splashBottom: Color.lerp(splashBottom, other.splashBottom, t)!,
    );
  }
}

// ==========================================
// BUILDCONTEXT EXTENSION
// ==========================================
// Mempermudah pemanggilan tema pada halaman.
// ==========================================

extension AppThemeContext on BuildContext {
  // Mengambil konfigurasi tema aktif.

  ThemeData get appTheme => Theme.of(this);

  // Memeriksa apakah Dark Mode sedang aktif.

  bool get isDarkMode => appTheme.brightness == Brightness.dark;

  // Memeriksa apakah Light Mode sedang aktif.

  bool get isLightMode => appTheme.brightness == Brightness.light;

  // Mengambil palet warna sesuai tema aktif.

  AppThemeColors get appColors {
    return appTheme.extension<AppThemeColors>() ??
        (isDarkMode ? AppThemeColors.dark : AppThemeColors.light);
  }
}
