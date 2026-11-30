import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ==============================================
// LASTSEEN - SETTINGS STORE
//
// Menyimpan preferensi pengguna secara lokal
// menggunakan SharedPreferencesAsync.
// ==============================================

class AppSettings {
  final bool defaultEnglishToIndonesian;
  final double ttsSpeechRate;
  final bool autoPlayAudio;
  final bool showFlashcardExamples;
  final bool adaptiveReviewReminder;
  final bool autoSaveScanHistory;
  final bool hapticFeedback;

  const AppSettings({
    this.defaultEnglishToIndonesian = true,
    this.ttsSpeechRate = 0.45,
    this.autoPlayAudio = false,
    this.showFlashcardExamples = true,
    this.adaptiveReviewReminder = true,
    this.autoSaveScanHistory = true,
    this.hapticFeedback = true,
  });

  String get languageDirectionLabel =>
      defaultEnglishToIndonesian ? 'English → Indonesia' : 'Indonesia → English';

  String get speechRateLabel {
    if (ttsSpeechRate <= 0.38) return 'Lambat';
    if (ttsSpeechRate >= 0.54) return 'Cepat';
    return 'Normal';
  }

  AppSettings copyWith({
    bool? defaultEnglishToIndonesian,
    double? ttsSpeechRate,
    bool? autoPlayAudio,
    bool? showFlashcardExamples,
    bool? adaptiveReviewReminder,
    bool? autoSaveScanHistory,
    bool? hapticFeedback,
  }) {
    return AppSettings(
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
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'defaultEnglishToIndonesian': defaultEnglishToIndonesian,
      'ttsSpeechRate': ttsSpeechRate,
      'autoPlayAudio': autoPlayAudio,
      'showFlashcardExamples': showFlashcardExamples,
      'adaptiveReviewReminder': adaptiveReviewReminder,
      'autoSaveScanHistory': autoSaveScanHistory,
      'hapticFeedback': hapticFeedback,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final rawRate = json['ttsSpeechRate'];
    final parsedRate = rawRate is num ? rawRate.toDouble() : 0.45;

    return AppSettings(
      defaultEnglishToIndonesian:
          json['defaultEnglishToIndonesian'] as bool? ?? true,
      ttsSpeechRate: parsedRate.clamp(0.30, 0.70).toDouble(),
      autoPlayAudio: json['autoPlayAudio'] as bool? ?? false,
      showFlashcardExamples: json['showFlashcardExamples'] as bool? ?? true,
      adaptiveReviewReminder: json['adaptiveReviewReminder'] as bool? ?? true,
      autoSaveScanHistory: json['autoSaveScanHistory'] as bool? ?? true,
      hapticFeedback: json['hapticFeedback'] as bool? ?? true,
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

      if (raw != null && raw.trim().isNotEmpty) {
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
