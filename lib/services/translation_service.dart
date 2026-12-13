import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'settings_store.dart';

// ==============================================
// LASTSEEN - TRANSLATION SERVICE
//
// Menghubungkan aplikasi Flutter ke server Flask
// (model MarianMT fine-tuned OPUS-100).
// ==============================================

class TranslationException implements Exception {
  final String message;

  const TranslationException(this.message);

  @override
  String toString() => message;
}

class TranslationService {
  TranslationService._();

  static const Duration _healthTimeout = Duration(seconds: 5);
  static const Duration _translateTimeout = Duration(seconds: 25);

  /// Mengambil alamat server aktif dari SettingsStore (fallback ke IP lokal default)
  static String get baseUrl {
    final raw = SettingsStore.notifier.value.serverApiUrl.trim();
    final url = raw.isEmpty ? AppSettings.defaultApiBaseUrl : raw;
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  /// Mengecek apakah server Flask & model MarianMT siap digunakan (GET /health)
  static Future<bool> checkHealth() async {
    try {
      final uri = Uri.parse('$baseUrl/health');
      final response = await http.get(uri).timeout(_healthTimeout);

      if (response.statusCode != 200) return false;

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) return false;

      return decoded['status'] == 'ok' && decoded['model_loaded'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Menerjemahkan satu teks (POST /translate)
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

  /// Menerjemahkan banyak teks sekaligus dalam 1 request (POST /translate)
  static Future<List<String>> translateBatch(
    List<String> texts, {
    String sourceLang = 'en',
    String targetLang = 'id',
  }) async {
    if (texts.isEmpty) return const [];

    if (SettingsStore.notifier.value.isOfflineMode) {
      throw const TranslationException(
        'Mode Offline sedang aktif, tetapi paket model offline belum tersedia. Ubah mode ke Otomatis atau Online di Settings.',
      );
    }

    final uri = Uri.parse('$baseUrl/translate');

    try {
      final response = await http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json; charset=utf-8',
              'Accept': 'application/json',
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

      final detail = (decoded is Map && decoded['detail'] != null)
          ? decoded['detail'].toString()
          : 'Server mengembalikan status HTTP ${response.statusCode}.';
      throw TranslationException(detail);
    } on TimeoutException {
      throw const TranslationException(
        'Koneksi ke server Flask habis waktu (timeout). Pastikan server menyala serta laptop dan HP berada di jaringan Wi-Fi yang sama.',
      );
    } on FormatException {
      throw const TranslationException(
        'Respons dari server tidak dapat dibaca (bukan format JSON).',
      );
    } on http.ClientException catch (e) {
      throw TranslationException(
        'Gagal terhubung ke server ($baseUrl): ${e.message}',
      );
    } catch (e) {
      if (e is TranslationException) rethrow;
      throw TranslationException('Terjadi kesalahan saat menerjemahkan: $e');
    }
  }
}