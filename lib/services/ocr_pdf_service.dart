import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'offline_ai_service.dart';
import 'settings_store.dart';
import 'translation_service.dart';

// ==============================================
// LASTSEEN - OCR & PDF SERVICE (HYBRID)
//
// - Mode Online   : Flask GPU (YOLOv8n + TrOCR-small + MarianMT + PyMuPDF)
// - Mode Offline  : OfflineAiService (ML Kit OCR/Translation + Syncfusion PDF)
// - Mode Otomatis : Prioritas server GPU, otomatis fallback offline
// ==============================================

class OcrBbox {
  final double left;
  final double top;
  final double width;
  final double height;

  const OcrBbox({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  factory OcrBbox.fromJson(Map<String, dynamic> json) {
    return OcrBbox(
      left: (json['left'] as num?)?.toDouble() ?? 0.0,
      top: (json['top'] as num?)?.toDouble() ?? 0.0,
      width: (json['width'] as num?)?.toDouble() ?? 0.0,
      height: (json['height'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class OcrBlock {
  final String text;
  final String translation;
  final double confidence;
  final OcrBbox bbox;

  const OcrBlock({
    required this.text,
    required this.translation,
    required this.confidence,
    required this.bbox,
  });

  factory OcrBlock.fromJson(Map<String, dynamic> json) {
    final rawBbox = json['bbox'];
    return OcrBlock(
      text: (json['text'] ?? '').toString(),
      translation: (json['translation'] ?? '').toString(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      bbox: OcrBbox.fromJson(
        rawBbox is Map ? Map<String, dynamic>.from(rawBbox) : const {},
      ),
    );
  }
}

class OcrTranslateResult {
  final String mode;
  final String sourceLang;
  final String targetLang;
  final int imageWidth;
  final int imageHeight;
  final List<OcrBlock> blocks;
  final String fullText;
  final String fullTranslation;
  final double elapsedMs;

  const OcrTranslateResult({
    required this.mode,
    required this.sourceLang,
    required this.targetLang,
    required this.blocks,
    required this.fullText,
    required this.fullTranslation,
    required this.elapsedMs,
    this.imageWidth = 0,
    this.imageHeight = 0,
  });

  factory OcrTranslateResult.fromJson(Map<String, dynamic> json) {
    final rawBlocks = (json['blocks'] as List?) ?? const [];
    return OcrTranslateResult(
      mode: (json['mode'] ?? 'photo').toString(),
      sourceLang: (json['source_lang'] ?? 'en').toString(),
      targetLang: (json['target_lang'] ?? 'id').toString(),
      imageWidth: (json['image_width'] as num?)?.toInt() ?? 0,
      imageHeight: (json['image_height'] as num?)?.toInt() ?? 0,
      blocks: [
        for (final item in rawBlocks)
          if (item is Map) OcrBlock.fromJson(Map<String, dynamic>.from(item)),
      ],
      fullText: (json['full_text'] ?? '').toString(),
      fullTranslation: (json['full_translation'] ?? '').toString(),
      elapsedMs: (json['elapsed_ms'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class PdfPageTranslation {
  final int pageNumber;
  final String extractionMethod; // 'pdf_text', 'ocr_fallback', 'pdf_text_offline'
  final String originalText;
  final String translatedText;

  const PdfPageTranslation({
    required this.pageNumber,
    required this.extractionMethod,
    required this.originalText,
    required this.translatedText,
  });

  factory PdfPageTranslation.fromJson(Map<String, dynamic> json) {
    return PdfPageTranslation(
      pageNumber: (json['page_number'] as num?)?.toInt() ?? 1,
      extractionMethod: (json['extraction_method'] ?? 'pdf_text').toString(),
      originalText: (json['original_text'] ?? '').toString(),
      translatedText: (json['translated_text'] ?? '').toString(),
    );
  }
}

class PdfTranslateResult {
  final String filename;
  final int totalPages;
  final int processedPages;
  final String sourceLang;
  final String targetLang;
  final List<PdfPageTranslation> pages;
  final double elapsedMs;

  const PdfTranslateResult({
    required this.filename,
    required this.totalPages,
    required this.processedPages,
    required this.sourceLang,
    required this.targetLang,
    required this.pages,
    required this.elapsedMs,
  });

  factory PdfTranslateResult.fromJson(Map<String, dynamic> json) {
    final rawPages = (json['pages'] as List?) ?? const [];
    return PdfTranslateResult(
      filename: (json['filename'] ?? 'document.pdf').toString(),
      totalPages: (json['total_pages'] as num?)?.toInt() ?? 0,
      processedPages: (json['processed_pages'] as num?)?.toInt() ?? 0,
      sourceLang: (json['source_lang'] ?? 'en').toString(),
      targetLang: (json['target_lang'] ?? 'id').toString(),
      pages: [
        for (final item in rawPages)
          if (item is Map)
            PdfPageTranslation.fromJson(Map<String, dynamic>.from(item)),
      ],
      elapsedMs: (json['elapsed_ms'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class OcrPdfService {
  OcrPdfService._();

  static const Duration _ocrTimeout = Duration(seconds: 45);
  static const Duration _realtimeTimeout = Duration(seconds: 8);
  static const Duration _pdfTimeout = Duration(seconds: 90);

  static String get _baseUrl => TranslationService.baseUrl;

  // Diagnostik AR hanya aktif di debug build dengan --dart-define.
  // Jangan aktifkan saat memindai dokumen yang bersifat pribadi.
  static const bool _arTraceEnabled = bool.fromEnvironment('LASTSEEN_AR_TRACE');
  static int _arTraceSequence = 0;

  static void _traceArResult(OcrTranslateResult result) {
    if (!kDebugMode || !_arTraceEnabled) return;

    final sequence = ++_arTraceSequence;
    debugPrint(
      '[AR_TRACE #$sequence] mode=${result.mode} '
      'lang=${result.sourceLang}->${result.targetLang} '
      'image=${result.imageWidth}x${result.imageHeight} '
      'blocks=${result.blocks.length} server_ms=${result.elapsedMs}',
    );

    for (var i = 0; i < result.blocks.length; i++) {
      final block = result.blocks[i];
      debugPrint(
        '[AR_TRACE #$sequence block=$i] ${jsonEncode({'text': block.text, 'translation': block.translation, 'confidence': block.confidence.isFinite ? block.confidence : null})}',
      );
    }
  }

  /// Kirim file gambar (dari path lokal) ke POST /ocr-translate
  static Future<OcrTranslateResult> scanImagePath(
    String filePath, {
    String sourceLang = 'en',
    String targetLang = 'id',
    bool translate = true,
    String mode = 'photo',
  }) async {
    final transMode = SettingsStore.notifier.value.translationMode;

    if (transMode == TranslationMode.offline) {
      return OfflineAiService.scanImagePathOffline(
        filePath,
        sourceLang: sourceLang,
        targetLang: targetLang,
        translate: translate,
        mode: mode,
      );
    }

    try {
      final uri = Uri.parse('$_baseUrl/ocr-translate');
      final request = http.MultipartRequest('POST', uri)
        ..headers['ngrok-skip-browser-warning'] = 'true'
        ..headers['Accept'] = 'application/json'
        ..fields['source_lang'] = sourceLang.trim().toLowerCase()
        ..fields['target_lang'] = targetLang.trim().toLowerCase()
        ..fields['translate'] = translate ? 'true' : 'false'
        ..fields['mode'] = mode
        ..files.add(await http.MultipartFile.fromPath('image', filePath));

      return await _sendOcrRequest(
        request,
        timeout: mode == 'realtime' ? _realtimeTimeout : _ocrTimeout,
      );
    } catch (e) {
      if (transMode == TranslationMode.automatic &&
          (!translate || await OfflineAiService.isEnIdPackReady())) {
        return OfflineAiService.scanImagePathOffline(
          filePath,
          sourceLang: sourceLang,
          targetLang: targetLang,
          translate: translate,
          mode: mode,
        );
      }
      rethrow;
    }
  }

  static Future<OcrTranslateResult> scanImageBytes(
    Uint8List bytes, {
    String filename = 'frame.jpg',
    String sourceLang = 'en',
    String targetLang = 'id',
    bool translate = true,
    String mode = 'realtime',
  }) async {
    final transMode = SettingsStore.notifier.value.translationMode;

    if (transMode == TranslationMode.offline) {
      return OfflineAiService.scanImageBytesOffline(
        bytes,
        sourceLang: sourceLang,
        targetLang: targetLang,
        translate: translate,
        mode: mode,
      );
    }

    try {
      final uri = Uri.parse('$_baseUrl/ocr-translate');
      final request = http.MultipartRequest('POST', uri)
        ..headers['ngrok-skip-browser-warning'] = 'true'
        ..headers['Accept'] = 'application/json'
        ..fields['source_lang'] = sourceLang.trim().toLowerCase()
        ..fields['target_lang'] = targetLang.trim().toLowerCase()
        ..fields['translate'] = translate ? 'true' : 'false'
        ..fields['mode'] = mode
        ..files.add(
          http.MultipartFile.fromBytes('image', bytes, filename: filename),
        );

      return await _sendOcrRequest(
        request,
        timeout: mode == 'realtime' ? _realtimeTimeout : _ocrTimeout,
      );
    } catch (e) {
      if (transMode == TranslationMode.automatic &&
          (!translate || await OfflineAiService.isEnIdPackReady())) {
        return OfflineAiService.scanImageBytesOffline(
          bytes,
          sourceLang: sourceLang,
          targetLang: targetLang,
          translate: translate,
          mode: mode,
        );
      }
      rethrow;
    }
  }

  static Future<OcrTranslateResult> _sendOcrRequest(
    http.MultipartRequest request, {
    required Duration timeout,
  }) async {
    try {
      final streamed = await request.send().timeout(timeout);
      final response = await http.Response.fromStream(streamed);
      final bodyText = utf8.decode(response.bodyBytes);
      final dynamic decoded = bodyText.isNotEmpty ? jsonDecode(bodyText) : null;

      if (response.statusCode == 200 && decoded is Map) {
        final result = OcrTranslateResult.fromJson(
          Map<String, dynamic>.from(decoded),
        );
        if (request.fields['mode'] == 'realtime') {
          _traceArResult(result);
        }
        return result;
      }

      final detail = (decoded is Map && decoded['detail'] != null)
          ? decoded['detail'].toString()
          : 'Server OCR mengembalikan status HTTP ${response.statusCode}.';
      throw TranslationException(detail);
    } on TimeoutException {
      throw const TranslationException(
        'Proses OCR melebihi batas waktu. Pastikan server cloud aktif atau unduh paket offline di Settings.',
      );
    } on SocketException {
      throw const TranslationException(
        'Tidak ada koneksi internet untuk OCR online.',
      );
    } on FormatException {
      throw const TranslationException(
        'Respons OCR dari server tidak valid. Pastikan server Colab aktif atau gunakan Mode Offline.',
      );
    } on http.ClientException catch (e) {
      throw TranslationException(
        'Gagal terhubung ke server OCR ($_baseUrl): ${e.message}',
      );
    } catch (e) {
      if (e is TranslationException) rethrow;
      throw TranslationException('Terjadi kesalahan saat memproses OCR: $e');
    }
  }

  static Future<PdfTranslateResult> translatePdf({
    String? filePath,
    Uint8List? bytes,
    String filename = 'document.pdf',
    String sourceLang = 'en',
    String targetLang = 'id',
    bool translate = true,
    int maxPages = 10,
  }) async {
    if (filePath == null && bytes == null) {
      throw const TranslationException('Berkas PDF belum dipilih.');
    }

    final transMode = SettingsStore.notifier.value.translationMode;

    if (transMode == TranslationMode.offline) {
      return OfflineAiService.translatePdfOffline(
        filePath: filePath,
        bytes: bytes,
        filename: filename,
        sourceLang: sourceLang,
        targetLang: targetLang,
        translate: translate,
        maxPages: maxPages,
      );
    }

    try {
      final uri = Uri.parse('$_baseUrl/pdf-translate');
      final request = http.MultipartRequest('POST', uri)
        ..headers['ngrok-skip-browser-warning'] = 'true'
        ..headers['Accept'] = 'application/json'
        ..fields['source_lang'] = sourceLang.trim().toLowerCase()
        ..fields['target_lang'] = targetLang.trim().toLowerCase()
        ..fields['translate'] = translate ? 'true' : 'false'
        ..fields['max_pages'] = maxPages.toString();

      if (bytes != null) {
        request.files.add(
          http.MultipartFile.fromBytes('file', bytes, filename: filename),
        );
      } else {
        request.files.add(await http.MultipartFile.fromPath('file', filePath!));
      }

      final streamed = await request.send().timeout(_pdfTimeout);
      final response = await http.Response.fromStream(streamed);
      final bodyText = utf8.decode(response.bodyBytes);
      final dynamic decoded = bodyText.isNotEmpty ? jsonDecode(bodyText) : null;

      if (response.statusCode == 200 && decoded is Map) {
        return PdfTranslateResult.fromJson(Map<String, dynamic>.from(decoded));
      }

      final detail = (decoded is Map && decoded['detail'] != null)
          ? decoded['detail'].toString()
          : 'Server PDF mengembalikan status HTTP ${response.statusCode}.';
      throw TranslationException(detail);
    } catch (e) {
      if (transMode == TranslationMode.automatic &&
          (!translate || await OfflineAiService.isEnIdPackReady())) {
        return OfflineAiService.translatePdfOffline(
          filePath: filePath,
          bytes: bytes,
          filename: filename,
          sourceLang: sourceLang,
          targetLang: targetLang,
          translate: translate,
          maxPages: maxPages,
        );
      }
      if (e is TranslationException) rethrow;
      throw TranslationException('Terjadi kesalahan saat memproses PDF: $e');
    }
  }
}
