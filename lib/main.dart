import 'package:flutter/material.dart';
import 'package:lastseen/screens/s01_onboarding.dart';
import 'package:lastseen/services/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await SettingsStore.load();
  } catch (_) {
    // Gunakan pengaturan bawaan jika penyimpanan belum tersedia.
  }

  runApp(const LastSeenApp());
}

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
          themeMode: settings.materialThemeMode,
          theme: ThemeData(
            brightness: Brightness.light,
            scaffoldBackgroundColor: const Color(0xFFF5F7FC),
            fontFamily: 'Inter',
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF4664F2),
              brightness: Brightness.light,
            ),
          ),
          darkTheme: ThemeData(
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF0F1322),
            fontFamily: 'Inter',
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF4664F2),
              brightness: Brightness.dark,
            ),
          ),
          home: const S01Onboarding(),
        );
      },
    );
  }
}
