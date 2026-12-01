import 'package:flutter/material.dart';

import 'package:lastseen/screens/s01_onboarding.dart';
import 'package:lastseen/services/settings_store.dart';
import 'package:lastseen/theme/app_theme.dart';

// ==========================================
// LASTSEEN - MAIN APPLICATION
// ==========================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await SettingsStore.load();
  } catch (_) {
    // Gunakan pengaturan bawaan jika
    // penyimpanan belum tersedia.
  }

  runApp(const LastSeenApp());
}

// ==========================================
// ROOT APPLICATION
// ==========================================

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
          // GLOBAL APPLICATION THEME
          // ==================================

          theme: AppTheme.light,

          darkTheme: AppTheme.dark,

          // Mengikuti pilihan tema pengguna
          // yang tersimpan di SettingsStore.

          themeMode: settings.materialThemeMode,

          // ==================================
          // THEME ANIMATION
          // ==================================

          themeAnimationDuration: AppTheme.animationDuration,

          themeAnimationCurve: AppTheme.animationCurve,

          // ==================================
          // HALAMAN AWAL
          // ==================================

          home: const S01Onboarding(),
        );
      },
    );
  }
}
