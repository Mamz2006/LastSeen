import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'ocr_pdf_service.dart';
import 'settings_store.dart';
import 'translation_service.dart';

// ==============================================
// LASTSEEN - OFFLINE AI SERVICE (ON-DEVICE)
//
// Menangani:
// - Unduh / hapus / sinkronisasi paket bahasa (en bawaan & id)
// - Terjemahan teks offline (ML Kit Translation)
// - OCR gambar & frame AR per-baris offline (ML Kit Text Recognition)
// - Ekstraksi & terjemahan PDF digital offline (Syncfusion PDF)
// ==============================================

class OfflineAiService {
  OfflineAiService._();

  static final OnDeviceTranslatorModelManager _modelManager =
      OnDeviceTranslatorModelManager();

  static TranslateLanguage _toMlKitLang(String code) {
    return code.trim().toLowerCase() == 'id'
        ? TranslateLanguage.indonesian
        : TranslateLanguage.english;
  }

  /// Ubah teks ALL-CAPS ke sentence case agar ML Kit menerjemahkan secara utuh
  static String _normalizeCasing(String text) {
    final trimmed = text.trim();
    if (trimmed.length < 4) return trimmed;

    final letters = RegExp(r'[A-Za-z]').allMatches(trimmed).toList();
    if (letters.length < 4) return trimmed;

    final upperCount = letters
        .where((m) => m.group(0) == m.group(0)!.toUpperCase())
        .length;
    if (upperCount / letters.length < 0.78) return trimmed;

    // Nama singkat berinisial (mis. "B.J. HABIBIE")
    if (trimmed.contains('.') &&
        trimmed.length <= 24 &&
        trimmed.split(RegExp(r'\s+')).length <= 3) {
      return trimmed.replaceAllMapped(RegExp(r'[A-Za-z]+'), (m) {
        final w = m.group(0)!;
        if (w.length == 1) return w.toUpperCase();
        return '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}';
      });
    }

    final lowered = trimmed.toLowerCase();
    final sentenced = lowered.replaceAllMapped(
      RegExp(r'''(^|[.!?]\s+)(["'(\u201c\u2018]*)([a-z])'''),
      (m) => '${m.group(1)}${m.group(2)}${m.group(3)!.toUpperCase()}',
    );
    return sentenced.replaceAll(RegExp(r'\bi\b'), 'I');
  }

  /// Cek apakah paket bahasa tertentu ('en' atau 'id') sudah terunduh di HP
  static Future<bool> isLanguageDownloaded(String code) async {
    return _modelManager.isModelDownloaded(_toMlKitLang(code).bcpCode);
  }

  /// Cek apakah pasangan Inggris & Indonesia siap dipakai offline
  static Future<bool> isEnIdPackReady() async {
    final hasEn = await isLanguageDownloaded('en');
    final hasId = await isLanguageDownloaded('id');
    return hasEn && hasId;
  }

  /// Sinkronkan status fisik model di penyimpanan HP dengan SettingsStore
  static Future<List<String>> syncDownloadedCodes() async {
    final codes = <String>[];
    if (await isLanguageDownloaded('id')) codes.add('id');
    // Bahasa Inggris adalah bahasa dasar bawaan ML Kit
    codes.add('en');

    await SettingsStore.update(
      (current) => current.copyWith(downloadedLanguageCodes: codes),
    );
    return codes;
  }

  /// Unduh paket bahasa ('id') ke perangkat
  static Future<bool> downloadLanguage(
    String code, {
    bool wifiOnly = false,
  }) async {
    final ok = await _modelManager.downloadModel(
      _toMlKitLang(code).bcpCode,
      isWifiRequired: wifiOnly,
    );
    await syncDownloadedCodes();
    return ok;
  }

  /// Hapus paket bahasa ('id') dari perangkat ('en' bawaan tidak dapat dihapus)
  static Future<bool> deleteLanguage(String code) async {
    if (code.trim().toLowerCase() == 'en') {
      return false;
    }
    final ok = await _modelManager.deleteModel(_toMlKitLang(code).bcpCode);
    await syncDownloadedCodes();
    return ok;
  }

  /// Terjemahkan daftar teks secara offline
  static Future<List<String>> translateBatchOffline(
    List<String> texts, {
    String sourceLang = 'en',
    String targetLang = 'id',
  }) async {
    if (texts.isEmpty) return const [];

    final ready = await isEnIdPackReady();
    if (!ready) {
      throw const TranslationException(
        'Paket bahasa offline (Bahasa Indonesia) belum diunduh. Unduh terlebih dahulu di menu Settings.',
      );
    }

    final translator = OnDeviceTranslator(
      sourceLanguage: _toMlKitLang(sourceLang),
      targetLanguage: _toMlKitLang(targetLang),
    );

    try {
      final results = <String>[];
      for (final text in texts) {
        final cleaned = _normalizeCasing(text);
        if (cleaned.isEmpty) {
          results.add('');
        } else {
          results.add(await translator.translateText(cleaned));
        }
      }
      return results;
    } finally {
      await translator.close();
    }
  }

  /// OCR + Terjemahan gambar dari path lokal secara offline
  static Future<OcrTranslateResult> scanImagePathOffline(
    String filePath, {
    String sourceLang = 'en',
    String targetLang = 'id',
    bool translate = true,
    String mode = 'photo',
  }) async {
    final sw = Stopwatch()..start();
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    int imgWidth = 0;
    int imgHeight = 0;
    try {
      final fileBytes = await File(filePath).readAsBytes();
      final decoded = img.decodeImage(fileBytes);
      if (decoded != null) {
        imgWidth = decoded.width;
        imgHeight = decoded.height;
      }
    } catch (_) {}

    try {
      final inputImage = InputImage.fromFilePath(filePath);
      final recognized = await recognizer.processImage(inputImage);

      final items = <({String text, Rect box})>[];
      if (mode == 'realtime') {
        // Ambil per baris agar kotak AR menempel presisi di atas teks
        for (final block in recognized.blocks) {
          for (final line in block.lines) {
            final t = line.text.trim();
            if (t.isNotEmpty) {
              items.add((text: t, box: line.boundingBox));
            }
          }
        }
      } else {
        for (final block in recognized.blocks) {
          final t = block.text.trim();
          if (t.isNotEmpty) {
            items.add((text: t, box: block.boundingBox));
          }
        }
      }

      final texts = items.map((e) => e.text).toList(growable: false);
      final translations = (translate && texts.isNotEmpty)
          ? await translateBatchOffline(
              texts,
              sourceLang: sourceLang,
              targetLang: targetLang,
            )
          : List<String>.filled(texts.length, '');

      final blocks = <OcrBlock>[];
      for (var i = 0; i < items.length; i++) {
        final box = items[i].box;
        blocks.add(
          OcrBlock(
            text: texts[i],
            translation: translations[i],
            confidence: 0.90,
            bbox: OcrBbox(
              left: box.left,
              top: box.top,
              width: box.width,
              height: box.height,
            ),
          ),
        );
      }

      sw.stop();
      return OcrTranslateResult(
        mode: mode,
        sourceLang: sourceLang,
        targetLang: targetLang,
        imageWidth: imgWidth,
        imageHeight: imgHeight,
        blocks: blocks,
        fullText: texts.join('\n'),
        fullTranslation: translations.join('\n'),
        elapsedMs: sw.elapsedMilliseconds.toDouble(),
      );
    } finally {
      await recognizer.close();
    }
  }

  /// OCR + Terjemahan dari bytes (dipakai oleh AR Live saat offline)
  static Future<OcrTranslateResult> scanImageBytesOffline(
    Uint8List bytes, {
    String sourceLang = 'en',
    String targetLang = 'id',
    bool translate = true,
    String mode = 'realtime',
  }) async {
    final tempDir = await getTemporaryDirectory();
    final tempFile = File(
      '${tempDir.path}/lastseen_offline_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await tempFile.writeAsBytes(bytes, flush: true);

    try {
      return await scanImagePathOffline(
        tempFile.path,
        sourceLang: sourceLang,
        targetLang: targetLang,
        translate: translate,
        mode: mode,
      );
    } finally {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    }
  }

  /// Ekstraksi + Terjemahan PDF digital secara offline
  static Future<PdfTranslateResult> translatePdfOffline({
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

    final sw = Stopwatch()..start();
    final pdfBytes = bytes ?? await File(filePath!).readAsBytes();
    final document = PdfDocument(inputBytes: pdfBytes);

    try {
      final totalPages = document.pages.count;
      final limit = totalPages < maxPages ? totalPages : maxPages;
      final extractor = PdfTextExtractor(document);
      final pages = <PdfPageTranslation>[];

      for (var i = 0; i < limit; i++) {
        final rawText = extractor
            .extractText(startPageIndex: i, endPageIndex: i)
            .trim();

        String translated = '';
        if (translate && rawText.isNotEmpty) {
          final res = await translateBatchOffline(
            [rawText],
            sourceLang: sourceLang,
            targetLang: targetLang,
          );
          translated = res.isNotEmpty ? res.first : '';
        }

        pages.add(
          PdfPageTranslation(
            pageNumber: i + 1,
            extractionMethod: 'pdf_text_offline',
            originalText: rawText,
            translatedText: translated,
          ),
        );
      }

      sw.stop();
      return PdfTranslateResult(
        filename: filename,
        totalPages: totalPages,
        processedPages: limit,
        sourceLang: sourceLang,
        targetLang: targetLang,
        pages: pages,
        elapsedMs: sw.elapsedMilliseconds.toDouble(),
      );
    } finally {
      document.dispose();
    }
  }
}