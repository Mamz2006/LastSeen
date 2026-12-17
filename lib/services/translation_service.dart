import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'offline_ai_service.dart';
import 'settings_store.dart';

// ==============================================
// LASTSEEN - TRANSLATION SERVICE (HYBRID)
//
// - Mode Online   : Server Flask GPU (MarianMT fine-tuned)
// - Mode Offline  : OfflineAiService (on-device)
// - Mode Otomatis : Prioritas server GPU, otomatis fallback offline
// ==============================================

class TranslationException implements Exception {
  final String message;

  const TranslationException(this.message);

  @override
  String toString() => message;
}

class TranslationService {
  TranslationService._();

  static const Duration _healthTimeout = Duration(seconds: 10);
  static const Duration _translateTimeout = Duration(seconds: 30);

  static const Map<String, String> _baseHeaders = {
    'Accept': 'application/json',
    'ngrok-skip-browser-warning': 'true',
  };

  static String get baseUrl {
    final raw = SettingsStore.notifier.value.serverApiUrl.trim();
    final url = raw.isEmpty ? AppSettings.defaultApiBaseUrl : raw;
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  static Future<bool> checkHealth() async {
    try {
      final uri = Uri.parse('$baseUrl/health');
      final response = await http
          .get(uri, headers: _baseHeaders)
          .timeout(_healthTimeout);

      if (response.statusCode != 200) return false;

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) return false;

      return decoded['status'] == 'ok' && decoded['model_loaded'] == true;
    } catch (_) {
      return false;
    }
  }

  static Future<String> translate(
    String text, {
    String sourceLang = 'en',
    String targetLang = 'id',
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return '';

    final results = await translateBatch(
      [cleaned],
      sourceLang: sourceLang,
      targetLang: targetLang,
    );

    return results.isNotEmpty ? results.first : '';
  }

  static Future<List<String>> translateBatch(
    List<String> texts, {
    String sourceLang = 'en',
    String targetLang = 'id',
  }) async {
    if (texts.isEmpty) return const [];

    final mode = SettingsStore.notifier.value.translationMode;

    // 1. Mode Offline -> langsung proses on-device
    if (mode == TranslationMode.offline) {
      return OfflineAiService.translateBatchOffline(
        texts,
        sourceLang: sourceLang,
        targetLang: targetLang,
      );
    }

    // 2. Mode Online / Otomatis -> coba server cloud GPU
    final uri = Uri.parse('$baseUrl/translate');
    try {
      final response = await http
          .post(
            uri,
            headers: const {
              ..._baseHeaders,
              'Content-Type': 'application/json; charset=utf-8',
            },
            body: jsonEncode({
              'texts': texts,
              'source_lang': sourceLang.trim().toLowerCase(),
              'target_lang': targetLang.trim().toLowerCase(),
            }),
          )
          .timeout(_translateTimeout);

      final bodyText = utf8.decode(response.bodyBytes);
      final dynamic decoded = bodyText.isNotEmpty ? jsonDecode(bodyText) : null;

      if (response.statusCode == 200 && decoded is Map<String, dynamic>) {
        final rawList = decoded['translations'];
        if (rawList is List) {
          return rawList.map((item) => item.toString()).toList(growable: false);
        }
        throw const TranslationException(
          'Format respons terjemahan dari server tidak valid.',
        );
      }

      // Jika mode Otomatis dan server tidak aktif / error (404/5xx) -> fallback offline
      if (mode == TranslationMode.automatic &&
          (response.statusCode == 404 || response.statusCode >= 500) &&
          await OfflineAiService.isEnIdPackReady()) {
        return await OfflineAiService.translateBatchOffline(
          texts,
          sourceLang: sourceLang,
          targetLang: targetLang,
        );
      }

      final detail = (decoded is Map && decoded['detail'] != null)
          ? decoded['detail'].toString()
          : 'Server mengembalikan status HTTP ${response.statusCode}.';
      throw TranslationException(detail);
    } on TimeoutException {
      if (mode == TranslationMode.automatic &&
          await OfflineAiService.isEnIdPackReady()) {
        return OfflineAiService.translateBatchOffline(
          texts,
          sourceLang: sourceLang,
          targetLang: targetLang,
        );
      }
      throw const TranslationException(
        'Koneksi ke server cloud habis waktu (timeout). Unduh paket bahasa offline di Settings untuk menerjemahkan tanpa internet.',
      );
    } on SocketException {
      if (mode == TranslationMode.automatic &&
          await OfflineAiService.isEnIdPackReady()) {
        return OfflineAiService.translateBatchOffline(
          texts,
          sourceLang: sourceLang,
          targetLang: targetLang,
        );
      }
      throw const TranslationException(
        'Tidak ada koneksi internet. Unduh paket bahasa offline di Settings agar tetap bisa menerjemahkan.',
      );
    } on FormatException {
      if (mode == TranslationMode.automatic &&
          await OfflineAiService.isEnIdPackReady()) {
        return OfflineAiService.translateBatchOffline(
          texts,
          sourceLang: sourceLang,
          targetLang: targetLang,
        );
      }
      throw const TranslationException(
        'Respons dari server tidak dapat dibaca. Pastikan server cloud aktif atau gunakan Mode Offline.',
      );
    } on http.ClientException catch (e) {
      if (mode == TranslationMode.automatic &&
          await OfflineAiService.isEnIdPackReady()) {
        return OfflineAiService.translateBatchOffline(
          texts,
          sourceLang: sourceLang,
          targetLang: targetLang,
        );
      }
      throw TranslationException(
        'Gagal terhubung ke server ($baseUrl): ${e.message}',
      );
    } catch (e) {
      if (e is TranslationException) rethrow;
      throw TranslationException('Terjadi kesalahan saat menerjemahkan: $e');
    }
  }
}