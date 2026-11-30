import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ==============================================
// LASTSEEN - SETTINGS STORE
//
// Menyimpan preferensi pengguna secara lokal:
// - Tema (Terang / Gelap / Sistem)
// - Bahasa Aplikasi (Indonesia / English)
// - Pengingat Belajar (Aktif, Jam, Hari)
// - Paket Bahasa Offline untuk Terjemahan
// - Preferensi Belajar, TTS, dan Pemindaian
// ==============================================

enum AppThemePreference {
  light,
  dark,
  system,
}

class OfflineLanguagePack {
  final String code;
  final String nameId;
  final String nameEn;
  final String nativeName;
  final int sizeMb;
  final bool downloaded;

  const OfflineLanguagePack({
    required this.code,
    required this.nameId,
    required this.nameEn,
    required this.nativeName,
    required this.sizeMb,
    this.downloaded = false,
  });

  String displayName(String appLanguage) =>
      appLanguage == 'en' ? nameEn : nameId;

  OfflineLanguagePack copyWith({bool? downloaded}) {
    return OfflineLanguagePack(
      code: code,
      nameId: nameId,
      nameEn: nameEn,
      nativeName: nativeName,
      sizeMb: sizeMb,
      downloaded: downloaded ?? this.downloaded,
    );
  }
}

class AppSettings {
  final AppThemePreference themePreference;
  final String appLanguage; // 'id' atau 'en'
  final bool defaultEnglishToIndonesian;
  final double ttsSpeechRate;
  final bool autoPlayAudio;
  final bool showFlashcardExamples;
  final bool adaptiveReviewReminder;
  final bool autoSaveScanHistory;
  final bool hapticFeedback;

  // Pengingat belajar
  final bool studyReminderEnabled;
  final int reminderHour;
  final int reminderMinute;
  final List<int> reminderDays; // 1 = Senin .. 7 = Minggu

  // Paket bahasa offline
  final List<String> downloadedLanguageCodes;
  final bool downloadOverWifiOnly;

  const AppSettings({
    this.themePreference = AppThemePreference.light,
    this.appLanguage = 'id',
    this.defaultEnglishToIndonesian = true,
    this.ttsSpeechRate = 0.45,
    this.autoPlayAudio = false,
    this.showFlashcardExamples = true,
    this.adaptiveReviewReminder = true,
    this.autoSaveScanHistory = true,
    this.hapticFeedback = true,
    this.studyReminderEnabled = false,
    this.reminderHour = 20,
    this.reminderMinute = 0,
    this.reminderDays = const [1, 2, 3, 4, 5, 6, 7],
    this.downloadedLanguageCodes = const ['id', 'en'],
    this.downloadOverWifiOnly = true,
  });

  static const List<OfflineLanguagePack> catalog = [
    OfflineLanguagePack(
      code: 'id',
      nameId: 'Bahasa Indonesia',
      nameEn: 'Indonesian',
      nativeName: 'Bahasa Indonesia',
      sizeMb: 28,
    ),
    OfflineLanguagePack(
      code: 'en',
      nameId: 'Bahasa Inggris',
      nameEn: 'English',
      nativeName: 'English',
      sizeMb: 30,
    ),
    OfflineLanguagePack(
      code: 'ja',
      nameId: 'Bahasa Jepang',
      nameEn: 'Japanese',
      nativeName: '日本語',
      sizeMb: 36,
    ),
    OfflineLanguagePack(
      code: 'ko',
      nameId: 'Bahasa Korea',
      nameEn: 'Korean',
      nativeName: '한국어',
      sizeMb: 34,
    ),
    OfflineLanguagePack(
      code: 'ar',
      nameId: 'Bahasa Arab',
      nameEn: 'Arabic',
      nativeName: 'العربية',
      sizeMb: 32,
    ),
    OfflineLanguagePack(
      code: 'zh',
      nameId: 'Bahasa Mandarin',
      nameEn: 'Chinese (Simplified)',
      nativeName: '中文',
      sizeMb: 38,
    ),
  ];

  ThemeMode get materialThemeMode {
    switch (themePreference) {
      case AppThemePreference.light:
        return ThemeMode.light;
      case AppThemePreference.dark:
        return ThemeMode.dark;
      case AppThemePreference.system:
        return ThemeMode.system;
    }
  }

  String get languageDirectionLabel =>
      defaultEnglishToIndonesian ? 'English → Indonesia' : 'Indonesia → English';

  String get speechRateLabel {
    if (ttsSpeechRate <= 0.38) {
      return appLanguage == 'en' ? 'Slow' : 'Lambat';
    }
    if (ttsSpeechRate >= 0.54) {
      return appLanguage == 'en' ? 'Fast' : 'Cepat';
    }
    return 'Normal';
  }

  String get formattedReminderTime {
    final hh = reminderHour.toString().padLeft(2, '0');
    final mm = reminderMinute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  List<OfflineLanguagePack> get offlinePacks {
    final downloadedSet = downloadedLanguageCodes.toSet();
    return catalog
        .map(
          (pack) => pack.copyWith(downloaded: downloadedSet.contains(pack.code)),
        )
        .toList(growable: false);
  }

  int get downloadedPackCount => offlinePacks.where((p) => p.downloaded).length;

  int get downloadedPackSizeMb => offlinePacks
      .where((p) => p.downloaded)
      .fold<int>(0, (sum, p) => sum + p.sizeMb);

  AppSettings copyWith({
    AppThemePreference? themePreference,
    String? appLanguage,
    bool? defaultEnglishToIndonesian,
    double? ttsSpeechRate,
    bool? autoPlayAudio,
    bool? showFlashcardExamples,
    bool? adaptiveReviewReminder,
    bool? autoSaveScanHistory,
    bool? hapticFeedback,
    bool? studyReminderEnabled,
    int? reminderHour,
    int? reminderMinute,
    List<int>? reminderDays,
    List<String>? downloadedLanguageCodes,
    bool? downloadOverWifiOnly,
  }) {
    return AppSettings(
      themePreference: themePreference ?? this.themePreference,
      appLanguage: appLanguage ?? this.appLanguage,
      defaultEnglishToIndonesian:
          defaultEnglishToIndonesian ?? this.defaultEnglishToIndonesian,
      ttsSpeechRate: ttsSpeechRate ?? this.ttsSpeechRate,
      autoPlayAudio: autoPlayAudio ?? this.autoPlayAudio,
      showFlashcardExamples:
          showFlashcardExamples ?? this.showFlashcardExamples,
      adaptiveReviewReminder:
          adaptiveReviewReminder ?? this.adaptiveReviewReminder,
      autoSaveScanHistory: autoSaveScanHistory ?? this.autoSaveScanHistory,
      hapticFeedback: hapticFeedback ?? this.hapticFeedback,
      studyReminderEnabled: studyReminderEnabled ?? this.studyReminderEnabled,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      reminderDays: reminderDays ?? this.reminderDays,
      downloadedLanguageCodes:
          downloadedLanguageCodes ?? this.downloadedLanguageCodes,
      downloadOverWifiOnly: downloadOverWifiOnly ?? this.downloadOverWifiOnly,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'themePreference': themePreference.name,
      'appLanguage': appLanguage,
      'defaultEnglishToIndonesian': defaultEnglishToIndonesian,
      'ttsSpeechRate': ttsSpeechRate,
      'autoPlayAudio': autoPlayAudio,
      'showFlashcardExamples': showFlashcardExamples,
      'adaptiveReviewReminder': adaptiveReviewReminder,
      'autoSaveScanHistory': autoSaveScanHistory,
      'hapticFeedback': hapticFeedback,
      'studyReminderEnabled': studyReminderEnabled,
      'reminderHour': reminderHour,
      'reminderMinute': reminderMinute,
      'reminderDays': reminderDays,
      'downloadedLanguageCodes': downloadedLanguageCodes,
      'downloadOverWifiOnly': downloadOverWifiOnly,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final rawRate = json['ttsSpeechRate'];
    final parsedRate = rawRate is num ? rawRate.toDouble() : 0.45;

    final rawTheme = json['themePreference']?.toString();
    final theme = AppThemePreference.values.firstWhere(
      (item) => item.name == rawTheme,
      orElse: () => AppThemePreference.light,
    );

    final rawLang = json['appLanguage']?.toString();
    final appLang = (rawLang == 'en' || rawLang == 'id') ? rawLang! : 'id';

    final rawDays = json['reminderDays'];
    final days = rawDays is List
        ? rawDays
            .whereType<num>()
            .map((e) => e.toInt())
            .where((d) => d >= 1 && d <= 7)
            .toSet()
            .toList()
        : const [1, 2, 3, 4, 5, 6, 7];
    days.sort();

    final rawCodes = json['downloadedLanguageCodes'];
    final validCodes = catalog.map((p) => p.code).toSet();
    final downloaded = rawCodes is List
        ? rawCodes
            .map((e) => e.toString().trim())
            .where(validCodes.contains)
            .toSet()
            .toList()
        : const ['id', 'en'];

    final hour = (json['reminderHour'] as num?)?.toInt() ?? 20;
    final minute = (json['reminderMinute'] as num?)?.toInt() ?? 0;

    return AppSettings(
      themePreference: theme,
      appLanguage: appLang,
      defaultEnglishToIndonesian:
          json['defaultEnglishToIndonesian'] as bool? ?? true,
      ttsSpeechRate: parsedRate.clamp(0.30, 0.70).toDouble(),
      autoPlayAudio: json['autoPlayAudio'] as bool? ?? false,
      showFlashcardExamples: json['showFlashcardExamples'] as bool? ?? true,
      adaptiveReviewReminder: json['adaptiveReviewReminder'] as bool? ?? true,
      autoSaveScanHistory: json['autoSaveScanHistory'] as bool? ?? true,
      hapticFeedback: json['hapticFeedback'] as bool? ?? true,
      studyReminderEnabled: json['studyReminderEnabled'] as bool? ?? false,
      reminderHour: hour.clamp(0, 23).toInt(),
      reminderMinute: minute.clamp(0, 59).toInt(),
      reminderDays: days.isEmpty ? const [1, 2, 3, 4, 5, 6, 7] : days,
      downloadedLanguageCodes: downloaded,
      downloadOverWifiOnly: json['downloadOverWifiOnly'] as bool? ?? true,
    );
  }
}

class SettingsStore {
  SettingsStore._();

  static final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  static const String _settingsKey = 'lastseen_app_settings_v1';

  static final ValueNotifier<AppSettings> notifier =
      ValueNotifier<AppSettings>(const AppSettings());

  static Future<void> _operationQueue = Future<void>.value();

  static Future<T> _runExclusive<T>(Future<T> Function() operation) {
    final completer = Completer<T>();

    _operationQueue = _operationQueue.then((_) async {
      try {
        final result = await operation();
        completer.complete(result);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }

  static Future<AppSettings> load() {
    return _runExclusive<AppSettings>(() async {
      final raw = await _prefs.getString(_settingsKey);

      if (raw == null || raw.trim().isEmpty) {
        const defaults = AppSettings();
        notifier.value = defaults;
        return defaults;
      }

      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw const FormatException('Format pengaturan tidak valid.');
      }

      final settings = AppSettings.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      notifier.value = settings;
      return settings;
    });
  }

  static Future<AppSettings> save(AppSettings settings) {
    return _runExclusive<AppSettings>(() async {
      final encoded = jsonEncode(settings.toJson());
      await _prefs.setString(_settingsKey, encoded);
      notifier.value = settings;
      return settings;
    });
  }

  static Future<AppSettings> update(
    AppSettings Function(AppSettings current) transform,
  ) {
    return _runExclusive<AppSettings>(() async {
      final raw = await _prefs.getString(_settingsKey);
      var current = notifier.value;

      if (raw != null && raw.trim().isEmpty == false) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            current = AppSettings.fromJson(Map<String, dynamic>.from(decoded));
          }
        } catch (_) {
          // Gunakan state terakhir jika JSON lama tidak terbaca.
        }
      }

      final updated = transform(current);
      await _prefs.setString(_settingsKey, jsonEncode(updated.toJson()));
      notifier.value = updated;
      return updated;
    });
  }

  static Future<AppSettings> reset() {
    return save(const AppSettings());
  }
}
