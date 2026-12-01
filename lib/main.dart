import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:lastseen/screens/s01_onboarding.dart';
import 'package:lastseen/services/settings_store.dart';

// ==============================================
// LASTSEEN - MAIN APPLICATION
// ==============================================
// - Global Light Mode
// - Global Dark Mode
// - Reactive Theme
// - Persistent Settings
// - Global Inter Typography
// ==============================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await SettingsStore.load();
  } catch (_) {
    // Gunakan pengaturan bawaan apabila
    // penyimpanan belum tersedia.
  }

  runApp(const LastSeenApp());
}

// ==============================================
// LASTSEEN THEME
// ==============================================

class LastSeenTheme {
  const LastSeenTheme._();

  // ==========================================
  // WARNA UTAMA
  // ==========================================

  static const Color primary = Color(0xFF4664F2);
  static const Color purple = Color(0xFF704CF7);

  static const Color green = Color(0xFF15A879);
  static const Color orange = Color(0xFFEC8C00);
  static const Color red = Color(0xFFE73752);

  // ==========================================
  // LIGHT MODE
  // ==========================================

  static const Color lightBackground = Color(0xFFF5F7FC);

  static const Color lightSurface = Colors.white;

  static const Color lightInk = Color(0xFF171C31);

  static const Color lightMuted = Color(0xFF8791AC);

  static const Color lightBorder = Color(0xFFE3E8F5);

  static const Color lightSelected = Color(0xFFE9EEFF);

  // ==========================================
  // DARK MODE
  // ==========================================

  static const Color darkBackground = Color(0xFF0F1322);

  static const Color darkSurface = Color(0xFF161B2E);

  static const Color darkInk = Color(0xFFF3F5FF);

  static const Color darkMuted = Color(0xFFA1AAC3);

  static const Color darkBorder = Color(0xFF28304A);

  static const Color darkPrimary = Color(0xFF7B93FF);

  static const Color darkSelected = Color(0xFF242D52);

  // ==========================================
  // GRADIENT LASTSEEN
  // Tetap sama pada kedua tema.
  // ==========================================

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF4265F0),
      Color(0xFF5654F2),
      Color(0xFF7448F8),
    ],
  );

  // ==========================================
  // DYNAMIC COLOR HELPERS
  // ==========================================

  static bool isDark(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark;
  }

  static Color background(BuildContext context) {
    return isDark(context) ? darkBackground : lightBackground;
  }

  static Color surface(BuildContext context) {
    return isDark(context) ? darkSurface : lightSurface;
  }

  static Color ink(BuildContext context) {
    return isDark(context) ? darkInk : lightInk;
  }

  static Color muted(BuildContext context) {
    return isDark(context) ? darkMuted : lightMuted;
  }

  static Color border(BuildContext context) {
    return isDark(context) ? darkBorder : lightBorder;
  }

  static Color accent(BuildContext context) {
    return isDark(context) ? darkPrimary : primary;
  }

  static Color selected(BuildContext context) {
    return isDark(context) ? darkSelected : lightSelected;
  }

  // ==========================================
  // LIGHT THEME
  // ==========================================

  static final ThemeData lightTheme = _buildTheme(Brightness.light);

  // ==========================================
  // DARK THEME
  // ==========================================

  static final ThemeData darkTheme = _buildTheme(Brightness.dark);

  // ==========================================
  // GLOBAL THEME BUILDER
  // ==========================================

  static ThemeData _buildTheme(
    Brightness brightness,
  ) {
    final isDark = brightness == Brightness.dark;

    final backgroundColor = isDark ? darkBackground : lightBackground;

    final surfaceColor = isDark ? darkSurface : lightSurface;

    final inkColor = isDark ? darkInk : lightInk;

    final mutedColor = isDark ? darkMuted : lightMuted;

    final borderColor = isDark ? darkBorder : lightBorder;

    final primaryColor = isDark ? darkPrimary : primary;

    final selectedColor = isDark ? darkSelected : lightSelected;

    // ======================================
    // GLOBAL COLOR SCHEME
    // ======================================

    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
    ).copyWith(
      primary: primaryColor,
      onPrimary: isDark ? darkBackground : Colors.white,
      secondary: isDark ? const Color(0xFFB3A0FF) : purple,
      surface: surfaceColor,
      onSurface: inkColor,
      onSurfaceVariant: mutedColor,
      primaryContainer: selectedColor,
      onPrimaryContainer: primaryColor,
      outline: borderColor,
      outlineVariant: borderColor,
      error: isDark ? const Color(0xFFFF8197) : red,
    );

    // ======================================
    // BASE THEME
    // ======================================

    final baseTheme = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Inter',
      colorScheme: colorScheme,
      scaffoldBackgroundColor: backgroundColor,
      canvasColor: surfaceColor,
      cardColor: surfaceColor,
      dividerColor: borderColor,
    );

    return baseTheme.copyWith(
      // ====================================
      // GLOBAL TEXT THEME
      // ====================================

      textTheme: baseTheme.textTheme.apply(
        bodyColor: inkColor,
        displayColor: inkColor,
      ),

      // ====================================
      // APP BAR
      // ====================================

      appBarTheme: AppBarTheme(
        backgroundColor: backgroundColor,
        foregroundColor: inkColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(
          color: inkColor,
        ),
        titleTextStyle: TextStyle(
          color: inkColor,
          fontFamily: 'Inter',
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        ),
      ),

      // ====================================
      // CARD
      // ====================================

      cardTheme: CardThemeData(
        color: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: borderColor,
          ),
        ),
      ),

      // ====================================
      // DIALOG
      // ====================================

      dialogTheme: DialogThemeData(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
        ),
        titleTextStyle: TextStyle(
          color: inkColor,
          fontFamily: 'Inter',
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
        contentTextStyle: TextStyle(
          color: mutedColor,
          fontFamily: 'Inter',
          fontSize: 13,
          height: 1.5,
        ),
      ),

      // ====================================
      // BOTTOM SHEET
      // ====================================

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaceColor,
        modalBackgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(28),
          ),
        ),
      ),

      // ====================================
      // TEXT INPUT
      // ====================================

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceColor,
        hintStyle: TextStyle(
          color: mutedColor,
          fontSize: 13,
        ),
        labelStyle: TextStyle(
          color: mutedColor,
          fontSize: 13,
        ),
        prefixIconColor: mutedColor,
        suffixIconColor: mutedColor,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(
            color: borderColor,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(
            color: primaryColor,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(
            color: colorScheme.error,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(
            color: colorScheme.error,
            width: 1.5,
          ),
        ),
      ),

      // ====================================
      // DIVIDER
      // ====================================

      dividerTheme: DividerThemeData(
        color: borderColor,
        thickness: 1,
        space: 1,
      ),

      // ====================================
      // ICON
      // ====================================

      iconTheme: IconThemeData(
        color: inkColor,
      ),

      // ====================================
      // BOTTOM NAVIGATION
      // ====================================

      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surfaceColor,
        selectedItemColor: primaryColor,
        unselectedItemColor: mutedColor,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),

      // ====================================
      // SNACKBAR
      // ====================================

      snackBarTheme: SnackBarThemeData(
        backgroundColor:
            isDark ? const Color(0xFF28304A) : const Color(0xFF171C31),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontFamily: 'Inter',
          fontSize: 13,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
  }
}

// ==============================================
// ROOT APPLICATION
// ==============================================

class LastSeenApp extends StatelessWidget {
  const LastSeenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: SettingsStore.notifier,
      builder: (context, settings, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,

          title: 'LastSeen',

          // ==================================
          // PENGATURAN TEMA GLOBAL
          // ==================================

          themeMode: settings.materialThemeMode,

          theme: LastSeenTheme.lightTheme,

          darkTheme: LastSeenTheme.darkTheme,

          // ==================================
          // ANIMASI PERUBAHAN TEMA
          // ==================================

          themeAnimationDuration: const Duration(milliseconds: 250),

          themeAnimationCurve: Curves.easeInOut,

          // ==================================
          // HALAMAN AWAL
          // ==================================

          home: const S01Onboarding(),
        );
      },
    );
  }
}
