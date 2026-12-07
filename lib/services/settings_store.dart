import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ==============================================
// LASTSEEN - SETTINGS STORE
//
// Menyimpan profil pengguna dan preferensi lokal:
// - Profil Pengguna (Nama, Username, Avatar)
// - Paket Bahasa Offline (Indonesia & Inggris)
// - Tema (Terang / Gelap)
// - Bahasa Aplikasi (Indonesia / English)
// - Pengingat Belajar (Aktif, Jam, Hari)
// - Preferensi TTS & Pemindaian
// - Mode Terjemahan (Online / Offline / Otomatis)
// - Alamat URL Server API
// ==============================================

enum AppThemePreference { light, dark }

// ==============================================
// MODE TERJEMAHAN
//
// Preferensi untuk kebutuhan frontend.
// Belum menjalankan model atau koneksi server.
// ==============================================

enum TranslationMode { online, offline, automatic }

// ==============================================
// OFFLINE LANGUAGE PACK
// ==============================================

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

// ==============================================
// APP SETTINGS MODEL
// ==============================================

class AppSettings {
  // ==========================================
  // PROFIL PENGGUNA
  // ==========================================

  final String userName;
  final String userHandle;
  final int avatarIndex;

  // ==========================================
  // TAMPILAN & BAHASA
  // ==========================================

  final AppThemePreference themePreference;
  final String appLanguage; // 'id' atau 'en'
  final bool defaultEnglishToIndonesian;

  // ==========================================
  // MODE TERJEMAHAN & SERVER API
  //
  // Hanya menyimpan preferensi pengguna.
  // Tidak melakukan permintaan jaringan.
  // Tidak menjalankan model penerjemah.
  // ==========================================

  final TranslationMode translationMode;
  final String serverApiUrl;

  // ==========================================
  // SUARA & SCAN
  // ==========================================

  final double ttsSpeechRate;
  final bool autoPlayAudio;
  final bool autoSaveScanHistory;
  final bool hapticFeedback;

  // ==========================================
  // PENGINGAT BELAJAR
  // ==========================================

  final bool studyReminderEnabled;
  final int reminderHour;
  final int reminderMinute;

  // 1 = Senin sampai 7 = Minggu
  final List<int> reminderDays;

  // ==========================================
  // PAKET BAHASA OFFLINE
  // ==========================================

  final List<String> downloadedLanguageCodes;
  final bool downloadOverWifiOnly;

  // ==========================================
  // DEFAULT SETTINGS
  // ==========================================

  const AppSettings({
    this.userName = 'Pelajar LastSeen',
    this.userHandle = '@pelajar',
    this.avatarIndex = 0,
    this.themePreference = AppThemePreference.light,
    this.appLanguage = 'id',
    this.defaultEnglishToIndonesian = true,

    // Mode awal untuk preferensi penerjemahan.
    // Tidak berarti model sudah tersedia.
    this.translationMode = TranslationMode.automatic,

    // URL kosong sampai alamat server tersedia.
    // Tidak menggunakan alamat server dummy.
    this.serverApiUrl = '',

    this.ttsSpeechRate = 0.45,
    this.autoPlayAudio = false,
    this.autoSaveScanHistory = true,
    this.hapticFeedback = true,
    this.studyReminderEnabled = false,
    this.reminderHour = 20,
    this.reminderMinute = 0,
    this.reminderDays = const [1, 2, 3, 4, 5, 6, 7],

    // Tidak ada paket yang dianggap terunduh
    // sebelum model bahasa asli tersedia.
    this.downloadedLanguageCodes = const [],
    this.downloadOverWifiOnly = true,
  });

  // ==========================================
  // KATALOG BAHASA OFFLINE
  //
  // sizeMb: 0 merupakan penanda sementara
  // bahwa ukuran model belum diketahui.
  //
  // Ukuran sebenarnya ditentukan setelah
  // model penerjemahan tersedia.
  // ==========================================

  static const List<OfflineLanguagePack> catalog = [
    OfflineLanguagePack(
      code: 'id',
      nameId: 'Bahasa Indonesia',
      nameEn: 'Indonesian',
      nativeName: 'Bahasa Indonesia',
      sizeMb: 0,
    ),
    OfflineLanguagePack(
      code: 'en',
      nameId: 'Bahasa Inggris',
      nameEn: 'English',
      nativeName: 'English',
      sizeMb: 0,
    ),
  ];

  // ==========================================
  // MATERIAL THEME
  // ==========================================

  ThemeMode get materialThemeMode {
    switch (themePreference) {
      case AppThemePreference.light:
        return ThemeMode.light;

      case AppThemePreference.dark:
        return ThemeMode.dark;
    }
  }

  // ==========================================
  // ARAH BAHASA TERJEMAHAN
  // ==========================================

  String get languageDirectionLabel => defaultEnglishToIndonesian
      ? 'English → Indonesia'
      : 'Indonesia → English';

  // ==========================================
  // LABEL MODE TERJEMAHAN
  //
  // Mendukung Bahasa Indonesia dan English.
  // Digunakan pada halaman Settings dan
  // halaman penerjemahan nantinya.
  // ==========================================

  String get translationModeLabel {
    switch (translationMode) {
      case TranslationMode.online:
        return 'Online';

      case TranslationMode.offline:
        return 'Offline';

      case TranslationMode.automatic:
        return appLanguage == 'en' ? 'Automatic' : 'Otomatis';
    }
  }

  // ==========================================
  // HELPER MODE TERJEMAHAN
  // ==========================================

  bool get isOnlineMode => translationMode == TranslationMode.online;

  bool get isOfflineMode => translationMode == TranslationMode.offline;

  bool get isAutomaticMode => translationMode == TranslationMode.automatic;

  // ==========================================
  // VALIDASI FORMAT URL SERVER
  //
  // URL kosong diperbolehkan karena server
  // belum diintegrasikan.
  //
  // URL yang diisi harus menggunakan HTTPS
  // sesuai kebutuhan komunikasi server SRS.
  //
  // Validasi ini hanya memeriksa format.
  // Tidak memeriksa apakah server aktif.
  // ==========================================

  static bool isValidServerApiUrl(String value) {
    final text = value.trim();

    if (text.isEmpty) {
      return true;
    }

    if (RegExp(r'\s').hasMatch(text)) {
      return false;
    }

    final uri = Uri.tryParse(text);

    if (uri == null) {
      return false;
    }

    return uri.scheme.toLowerCase() == 'https' &&
        uri.hasAuthority &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment;
  }

  // ==========================================
  // STATUS KONFIGURASI SERVER
  //
  // True hanya berarti URL telah diisi dengan
  // format yang valid.
  //
  // Bukan status koneksi atau health check.
  // ==========================================

  bool get hasServerApiUrl =>
      serverApiUrl.trim().isNotEmpty && isValidServerApiUrl(serverApiUrl);

  // ==========================================
  // LABEL KECEPATAN PELAFALAN
  // ==========================================

  String get speechRateLabel {
    if (ttsSpeechRate <= 0.38) {
      return appLanguage == 'en' ? 'Slow' : 'Lambat';
    }

    if (ttsSpeechRate >= 0.54) {
      return appLanguage == 'en' ? 'Fast' : 'Cepat';
    }

    return 'Normal';
  }

  // ==========================================
  // FORMAT WAKTU PENGINGAT
  // ==========================================

  String get formattedReminderTime {
    final hh = reminderHour.toString().padLeft(2, '0');

    final mm = reminderMinute.toString().padLeft(2, '0');

    return '$hh:$mm';
  }

  // ==========================================
  // DAFTAR PAKET BAHASA
  // ==========================================

  List<OfflineLanguagePack> get offlinePacks {
    final downloadedSet = downloadedLanguageCodes.toSet();

    return catalog
        .map(
          (pack) =>
              pack.copyWith(downloaded: downloadedSet.contains(pack.code)),
        )
        .toList(growable: false);
  }

  // ==========================================
  // JUMLAH PAKET TERUNDUH
  // ==========================================

  int get downloadedPackCount =>
      offlinePacks.where((pack) => pack.downloaded).length;

  // ==========================================
  // TOTAL UKURAN PAKET
  // ==========================================

  int get downloadedPackSizeMb => offlinePacks
      .where((pack) => pack.downloaded)
      .fold<int>(0, (sum, pack) => sum + pack.sizeMb);

  // ==========================================
  // COPY SETTINGS
  //
  // Mengubah pengaturan tertentu tanpa
  // menghilangkan pengaturan lainnya.
  // ==========================================

  AppSettings copyWith({
    String? userName,
    String? userHandle,
    int? avatarIndex,
    AppThemePreference? themePreference,
    String? appLanguage,
    bool? defaultEnglishToIndonesian,
    TranslationMode? translationMode,
    String? serverApiUrl,
    double? ttsSpeechRate,
    bool? autoPlayAudio,
    bool? autoSaveScanHistory,
    bool? hapticFeedback,
    bool? studyReminderEnabled,
    int? reminderHour,
    int? reminderMinute,
    List<int>? reminderDays,
    List<String>? downloadedLanguageCodes,
    bool? downloadOverWifiOnly,
  }) {
    final nextServerApiUrl = (serverApiUrl ?? this.serverApiUrl).trim();

    if (!isValidServerApiUrl(nextServerApiUrl)) {
      throw ArgumentError('Alamat URL server API tidak valid.');
    }

    return AppSettings(
      userName: userName ?? this.userName,
      userHandle: userHandle ?? this.userHandle,
      avatarIndex: avatarIndex ?? this.avatarIndex,
      themePreference: themePreference ?? this.themePreference,
      appLanguage: appLanguage ?? this.appLanguage,
      defaultEnglishToIndonesian:
          defaultEnglishToIndonesian ?? this.defaultEnglishToIndonesian,
      translationMode: translationMode ?? this.translationMode,
      serverApiUrl: nextServerApiUrl,
      ttsSpeechRate: ttsSpeechRate ?? this.ttsSpeechRate,
      autoPlayAudio: autoPlayAudio ?? this.autoPlayAudio,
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

  // ==========================================
  // CONVERT SETTINGS TO JSON
  // ==========================================

  Map<String, dynamic> toJson() {
    return {
      'userName': userName,
      'userHandle': userHandle,
      'avatarIndex': avatarIndex,
      'themePreference': themePreference.name,
      'appLanguage': appLanguage,
      'defaultEnglishToIndonesian': defaultEnglishToIndonesian,
      'translationMode': translationMode.name,
      'serverApiUrl': serverApiUrl,
      'ttsSpeechRate': ttsSpeechRate,
      'autoPlayAudio': autoPlayAudio,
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

  // ==========================================
  // CONVERT JSON TO SETTINGS
  // ==========================================

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    // ========================================
    // KECEPATAN PELAFALAN
    // ========================================

    final rawRate = json['ttsSpeechRate'];

    final parsedRate = rawRate is num ? rawRate.toDouble() : 0.45;

    // ========================================
    // TEMA APLIKASI
    // ========================================

    final rawTheme = json['themePreference']?.toString();

    final theme = AppThemePreference.values.firstWhere(
      (item) => item.name == rawTheme,
      orElse: () => AppThemePreference.light,
    );

    // ========================================
    // BAHASA APLIKASI
    // ========================================

    final rawLang = json['appLanguage']?.toString();

    final appLang = (rawLang == 'en' || rawLang == 'id') ? rawLang! : 'id';

    // ========================================
    // MODE TERJEMAHAN
    //
    // Pengaturan versi lama belum memiliki
    // field translationMode.
    //
    // Gunakan Otomatis sebagai nilai awal
    // tanpa menghapus preferensi lainnya.
    // ========================================

    final rawMode = json['translationMode']?.toString();

    final mode = TranslationMode.values.firstWhere(
      (item) => item.name == rawMode,
      orElse: () => TranslationMode.automatic,
    );

    // ========================================
    // URL SERVER API
    //
    // Jika belum tersedia pada data lama,
    // gunakan string kosong.
    //
    // Jangan menganggap server terhubung
    // hanya karena URL telah tersimpan.
    // ========================================

    final rawServerUrl = json['serverApiUrl']?.toString().trim() ?? '';

    final serverUrl = isValidServerApiUrl(rawServerUrl) ? rawServerUrl : '';

    // ========================================
    // HARI PENGINGAT BELAJAR
    //
    // Menggunakan list yang dapat diubah
    // agar fungsi sort() tidak error.
    // ========================================

    final rawDays = json['reminderDays'];

    final days = rawDays is List
        ? rawDays
              .whereType<num>()
              .map((e) => e.toInt())
              .where((d) => d >= 1 && d <= 7)
              .toSet()
              .toList()
        : <int>[1, 2, 3, 4, 5, 6, 7];

    days.sort();

    // ========================================
    // PAKET BAHASA OFFLINE
    //
    // Abaikan status unduhan simulasi
    // yang sebelumnya tersimpan.
    //
    // Belum ada model bahasa asli.
    // ========================================

    final downloaded = <String>[];

    // ========================================
    // WAKTU PENGINGAT
    // ========================================

    final hour = (json['reminderHour'] as num?)?.toInt() ?? 20;

    final minute = (json['reminderMinute'] as num?)?.toInt() ?? 0;

    // ========================================
    // PROFIL PENGGUNA
    // ========================================

    final rawName = json['userName']?.toString().trim() ?? '';

    final rawHandle = json['userHandle']?.toString().trim() ?? '';

    final rawAvatar = (json['avatarIndex'] as num?)?.toInt() ?? 0;

    // ========================================
    // RETURN SETTINGS
    // ========================================

    return AppSettings(
      userName: rawName.isEmpty ? 'Pelajar LastSeen' : rawName,
      userHandle: rawHandle.isEmpty ? '@pelajar' : rawHandle,
      avatarIndex: rawAvatar.clamp(0, 5).toInt(),
      themePreference: theme,
      appLanguage: appLang,
      defaultEnglishToIndonesian:
          json['defaultEnglishToIndonesian'] as bool? ?? true,
      translationMode: mode,
      serverApiUrl: serverUrl,
      ttsSpeechRate: parsedRate.clamp(0.30, 0.70).toDouble(),
      autoPlayAudio: json['autoPlayAudio'] as bool? ?? false,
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

// ==============================================
// SETTINGS STORE SERVICE
// ==============================================

class SettingsStore {
  SettingsStore._();

  // ==========================================
  // LOCAL STORAGE
  // ==========================================

  static final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  // Storage key lama tetap dipertahankan
  // agar pengaturan pengguna tidak hilang.

  static const String _settingsKey = 'lastseen_app_settings_v1';

  // ==========================================
  // SETTINGS NOTIFIER
  //
  // Memberitahukan perubahan pengaturan
  // kepada halaman yang mendengarkannya.
  // ==========================================

  static final ValueNotifier<AppSettings> notifier = ValueNotifier<AppSettings>(
    const AppSettings(),
  );

  // ==========================================
  // OPERATION QUEUE
  //
  // Menjalankan operasi penyimpanan secara
  // berurutan untuk mengurangi konflik data.
  // ==========================================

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

  // ==========================================
  // LOAD SETTINGS
  // ==========================================

  static Future<AppSettings> load() {
    return _runExclusive<AppSettings>(() async {
      final raw = await _prefs.getString(_settingsKey);

      // Pengguna baru atau pengaturan
      // belum pernah disimpan.

      if (raw == null || raw.trim().isEmpty) {
        const defaults = AppSettings();

        notifier.value = defaults;

        return defaults;
      }

      // Membaca pengaturan yang tersimpan.

      final decoded = jsonDecode(raw);

      if (decoded is! Map) {
        throw const FormatException('Format pengaturan tidak valid.');
      }

      final settings = AppSettings.fromJson(Map<String, dynamic>.from(decoded));

      notifier.value = settings;

      return settings;
    });
  }

  // ==========================================
  // SAVE SETTINGS
  // ==========================================

  static Future<AppSettings> save(AppSettings settings) {
    return _runExclusive<AppSettings>(() async {
      // Memastikan URL valid sebelum
      // pengaturan ditulis ke penyimpanan.

      final validated = settings.copyWith();

      final encoded = jsonEncode(validated.toJson());

      await _prefs.setString(_settingsKey, encoded);

      notifier.value = validated;

      return validated;
    });
  }

  // ==========================================
  // UPDATE SETTINGS
  //
  // Membaca data lama sebelum melakukan
  // perubahan terhadap pengaturan tertentu.
  //
  // Jika data lama tidak valid, penyimpanan
  // dibatalkan agar data pengguna tidak
  // langsung tertimpa.
  // ==========================================

  static Future<AppSettings> update(
    AppSettings Function(AppSettings current) transform,
  ) {
    return _runExclusive<AppSettings>(() async {
      final raw = await _prefs.getString(_settingsKey);

      AppSettings current = notifier.value;

      // Membaca data pengaturan terbaru
      // yang tersimpan pada perangkat.

      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);

        if (decoded is! Map) {
          throw const FormatException('Format pengaturan tidak valid.');
        }

        current = AppSettings.fromJson(Map<String, dynamic>.from(decoded));
      }

      // Menerapkan perubahan yang diminta.
      // Validasi dilakukan sebelum disimpan.

      final updated = transform(current).copyWith();

      // Menyimpan hasil perubahan.

      await _prefs.setString(_settingsKey, jsonEncode(updated.toJson()));

      // Memperbarui halaman yang menggunakan
      // pengaturan aplikasi.

      notifier.value = updated;

      return updated;
    });
  }

  // ==========================================
  // RESET SETTINGS
  //
  // Mengembalikan pengaturan aplikasi
  // ke nilai awal.
  //
  // Tidak menghapus kosakata atau progres
  // yang tersimpan pada LearningStore.
  //
  // Mode terjemahan kembali ke Otomatis.
  // Alamat URL server kembali kosong.
  // ==========================================

  static Future<AppSettings> reset() {
    return save(const AppSettings());
  }
}
