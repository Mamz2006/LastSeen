import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ==========================================
// LASTSEEN - PDF HISTORY STORE
//
// Penyimpanan riwayat dokumen PDF.
//
// - Penyimpanan lokal permanen.
// - Menyimpan salinan dokumen asli.
// - Tidak membutuhkan koneksi internet.
// - Tidak membutuhkan proses terjemahan.
// - Maksimal 5 dokumen terakhir.
// - Mencegah duplikasi dokumen.
// - Mendukung pembukaan kembali PDF.
// - Mendukung penghapusan riwayat.
// - Tidak menggunakan data dummy.
// ==========================================

// ==========================================
// MODEL RIWAYAT PDF
// ==========================================

@immutable
class PdfHistoryItem {
  final String id;
  final String name;
  final String path;
  final int size;
  final DateTime importedAt;
  final DateTime lastOpenedAt;

  const PdfHistoryItem({
    required this.id,
    required this.name,
    required this.path,
    required this.size,
    required this.importedAt,
    required this.lastOpenedAt,
  });

  // ========================================
  // COPY WITH
  // ========================================

  PdfHistoryItem copyWith({
    String? id,
    String? name,
    String? path,
    int? size,
    DateTime? importedAt,
    DateTime? lastOpenedAt,
  }) {
    return PdfHistoryItem(
      id: id ?? this.id,
      name: name ?? this.name,
      path: path ?? this.path,
      size: size ?? this.size,
      importedAt: importedAt ?? this.importedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
    );
  }

  // ========================================
  // KONVERSI KE JSON
  // ========================================

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'path': path,
      'size': size,
      'importedAt': importedAt.toIso8601String(),
      'lastOpenedAt': lastOpenedAt.toIso8601String(),
    };
  }

  // ========================================
  // MEMBACA JSON
  // ========================================

  factory PdfHistoryItem.fromJson(
    Map<String, dynamic> json,
  ) {
    return PdfHistoryItem(
      id: json['id'] as String,
      name: json['name'] as String,
      path: json['path'] as String,
      size: (json['size'] as num).toInt(),
      importedAt: DateTime.parse(
        json['importedAt'] as String,
      ),
      lastOpenedAt: DateTime.parse(
        json['lastOpenedAt'] as String,
      ),
    );
  }

  // ========================================
  // FORMAT UKURAN FILE
  // ========================================

  String get formattedSize {
    if (size < 1024) {
      return '$size B';
    }

    if (size < 1024 * 1024) {
      return '${(size / 1024).toStringAsFixed(1)} KB';
    }

    if (size < 1024 * 1024 * 1024) {
      return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    return '${(size / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  // ========================================
  // CEK KETERSEDIAAN FILE
  // ========================================

  Future<bool> exists() async {
    if (kIsWeb) return false;

    try {
      final file = File(path);

      return await file.exists() && await file.length() > 0;
    } catch (_) {
      return false;
    }
  }
}

// ==========================================
// PDF HISTORY STORE
// ==========================================

class PdfHistoryStore {
  const PdfHistoryStore._();

  // ========================================
  // KONFIGURASI PENYIMPANAN
  // ========================================

  static const String _historyKey = 'lastseen_pdf_history_v1';

  static const String _directoryName = 'lastseen_pdf_documents';

  static const int maxHistory = 5;

  static final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  // ========================================
  // NOTIFIER
  //
  // Digunakan untuk memperbarui halaman
  // ketika riwayat PDF berubah.
  // ========================================

  static final ValueNotifier<int> _changes = ValueNotifier<int>(0);

  static ValueListenable<int> get changes => _changes;

  static void _notifyChanges() {
    _changes.value++;
  }

  // ========================================
  // ANTRIAN OPERASI
  //
  // Mencegah proses simpan dan hapus
  // berjalan bersamaan.
  // ========================================

  static Future<void> _queue = Future<void>.value();

  static Future<T> _runExclusive<T>(
    Future<T> Function() operation,
  ) {
    final result = _queue.then<T>(
      (_) => operation(),
    );

    _queue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );

    return result;
  }

  // ========================================
  // VALIDASI PLATFORM
  //
  // Penyimpanan ini menggunakan file lokal.
  // Ditujukan untuk Android dan iOS.
  // ========================================

  static void _checkPlatform() {
    if (kIsWeb) {
      throw UnsupportedError(
        'Penyimpanan riwayat PDF lokal '
        'belum mendukung browser.',
      );
    }
  }

  // ========================================
  // DIREKTORI PENYIMPANAN PDF
  // ========================================

  static Future<Directory> _getPdfDirectory() async {
    _checkPlatform();

    final appDirectory = await getApplicationDocumentsDirectory();

    final pdfDirectory = Directory(
      '${appDirectory.path}'
      '${Platform.pathSeparator}'
      '$_directoryName',
    );

    if (!await pdfDirectory.exists()) {
      await pdfDirectory.create(
        recursive: true,
      );
    }

    return pdfDirectory;
  }

  // ========================================
  // MEMBUAT ID DOKUMEN
  // ========================================

  static int _idCounter = 0;

  static String _createId() {
    final timestamp = DateTime.now().microsecondsSinceEpoch;

    return 'pdf_${timestamp}_${_idCounter++}';
  }

  // ========================================
  // VALIDASI NAMA FILE
  // ========================================

  static String _normalizeName(String name) {
    final normalized = name.replaceAll('\\', '/').split('/').last.trim();

    if (normalized.isEmpty) {
      throw ArgumentError(
        'Nama dokumen tidak valid.',
      );
    }

    if (!normalized.toLowerCase().endsWith('.pdf')) {
      throw ArgumentError(
        'Format dokumen harus PDF.',
      );
    }

    return normalized;
  }

  // ========================================
  // VALIDASI FILE PDF
  //
  // Memeriksa:
  // - File tersedia.
  // - File tidak kosong.
  // - Memiliki penanda header PDF.
  //
  // Validasi struktur lengkap dilakukan
  // oleh PDF Reader saat membuka dokumen.
  // ========================================

  static Future<void> _validatePdf(
    File file,
  ) async {
    if (!await file.exists()) {
      throw StateError(
        'Dokumen PDF tidak ditemukan.',
      );
    }

    final length = await file.length();

    if (length < 5) {
      throw StateError(
        'Dokumen PDF kosong atau tidak valid.',
      );
    }

    final handle = await file.open(
      mode: FileMode.read,
    );

    try {
      final readLength = length < 1024 ? length : 1024;

      final bytes = await handle.read(
        readLength,
      );

      final header = latin1.decode(bytes);

      if (!header.contains('%PDF-')) {
        throw const FormatException(
          'File bukan dokumen PDF yang valid.',
        );
      }
    } finally {
      await handle.close();
    }
  }

  // ========================================
  // MEMBANDINGKAN ISI FILE
  //
  // Dokumen dengan nama dan ukuran sama
  // belum tentu memiliki isi yang sama.
  //
  // Perbandingan dilakukan bertahap agar
  // tidak membaca seluruh PDF ke memori.
  // ========================================

  static Future<bool> _sameContent(
    File first,
    File second,
  ) async {
    if (!await first.exists() || !await second.exists()) {
      return false;
    }

    if (await first.length() != await second.length()) {
      return false;
    }

    final firstHandle = await first.open(
      mode: FileMode.read,
    );

    try {
      final secondHandle = await second.open(
        mode: FileMode.read,
      );

      try {
        const chunkSize = 64 * 1024;

        while (true) {
          final firstBytes = await firstHandle.read(chunkSize);

          final secondBytes = await secondHandle.read(chunkSize);

          if (firstBytes.length != secondBytes.length) {
            return false;
          }

          if (firstBytes.isEmpty) {
            return true;
          }

          for (int index = 0; index < firstBytes.length; index++) {
            if (firstBytes[index] != secondBytes[index]) {
              return false;
            }
          }
        }
      } finally {
        await secondHandle.close();
      }
    } finally {
      await firstHandle.close();
    }
  }

  // ========================================
  // MEMBACA RIWAYAT DARI SHARED PREFERENCES
  // ========================================

  static Future<List<PdfHistoryItem>> _readHistory() async {
    final raw = await _prefs.getString(
      _historyKey,
    );

    if (raw == null || raw.trim().isEmpty) {
      return [];
    }

    final decoded = jsonDecode(raw);

    if (decoded is! List) {
      throw const FormatException(
        'Format riwayat PDF tidak valid.',
      );
    }

    final history = <PdfHistoryItem>[];

    final directory = await _getPdfDirectory();

    for (final entry in decoded) {
      try {
        if (entry is! Map<String, dynamic>) {
          continue;
        }

        final item = PdfHistoryItem.fromJson(
          entry,
        );

        if (!RegExp(
          r'^pdf_\d+_\d+$',
        ).hasMatch(item.id)) {
          continue;
        }

        if (item.name.trim().isEmpty || item.size <= 0) {
          continue;
        }

        // Lokasi file dibentuk kembali dari
        // direktori aplikasi saat ini.
        // Tidak bergantung pada path lama.

        final currentPath = '${directory.path}'
            '${Platform.pathSeparator}'
            '${item.id}.pdf';

        history.add(
          item.copyWith(
            path: currentPath,
          ),
        );
      } catch (_) {
        // Lewati item yang rusak tanpa
        // menghapus riwayat lainnya.
      }
    }

    history.sort(
      (a, b) => b.lastOpenedAt.compareTo(
        a.lastOpenedAt,
      ),
    );

    return history;
  }

  // ========================================
  // MENYIMPAN RIWAYAT
  // ========================================

  static Future<void> _writeHistory(
    List<PdfHistoryItem> history,
  ) async {
    final data = history.map((item) => item.toJson()).toList();

    await _prefs.setString(
      _historyKey,
      jsonEncode(data),
    );
  }

  // ========================================
  // HAPUS SALINAN PDF INTERNAL
  //
  // Hanya menghapus file dalam folder
  // penyimpanan PDF milik LastSeen.
  //
  // File asli pengguna tidak dihapus.
  // ========================================

  static Future<void> _deleteManagedFile(
    PdfHistoryItem item,
  ) async {
    try {
      final directory = await _getPdfDirectory();

      if (!RegExp(
        r'^pdf_\d+_\d+$',
      ).hasMatch(item.id)) {
        return;
      }

      final expectedPath = '${directory.path}'
          '${Platform.pathSeparator}'
          '${item.id}.pdf';

      final file = File(expectedPath);

      if (await file.exists()) {
        await file.delete();
      }
    } catch (error) {
      debugPrint(
        'Gagal membersihkan salinan PDF: $error',
      );
    }
  }

  // ========================================
  // LOAD HISTORY INTERNAL
  //
  // Membersihkan entri dokumen yang
  // sudah tidak tersedia.
  // ========================================

  static Future<List<PdfHistoryItem>> _loadAvailableHistory() async {
    final stored = await _readHistory();

    final available = <PdfHistoryItem>[];

    for (final item in stored) {
      if (await item.exists()) {
        available.add(item);
      }
    }

    if (available.length != stored.length) {
      await _writeHistory(available);

      _notifyChanges();
    }

    return available;
  }

  // ========================================
  // LOAD HISTORY
  //
  // Dipanggil saat halaman S06 dibuka.
  // ========================================

  static Future<List<PdfHistoryItem>> load() {
    return _runExclusive(() async {
      _checkPlatform();

      final history = await _loadAvailableHistory();

      return List<PdfHistoryItem>.unmodifiable(
        history,
      );
    });
  }

  // ========================================
  // JUMLAH DOKUMEN
  // ========================================

  static Future<int> getCount() async {
    final history = await load();

    return history.length;
  }

  // ========================================
  // SIMPAN PDF DARI FILE PICKER
  //
  // 1. Validasi dokumen.
  // 2. Periksa duplikasi.
  // 3. Salin ke penyimpanan internal.
  // 4. Simpan metadata.
  // 5. Perbarui daftar file terakhir.
  //
  // Tidak memerlukan proses terjemahan.
  // ========================================

  static Future<PdfHistoryItem> savePdf({
    required String sourcePath,
    required String fileName,
  }) {
    return _runExclusive(() async {
      _checkPlatform();

      final name = _normalizeName(
        fileName,
      );

      if (sourcePath.trim().isEmpty) {
        throw ArgumentError(
          'Lokasi dokumen tidak tersedia.',
        );
      }

      final sourceFile = File(sourcePath);

      await _validatePdf(sourceFile);

      final sourceSize = await sourceFile.length();

      final history = await _loadAvailableHistory();

      final now = DateTime.now();

      // ====================================
      // PERIKSA DUPLIKASI
      // ====================================

      PdfHistoryItem? existing;

      for (final item in history) {
        final sameName = item.name.toLowerCase() == name.toLowerCase();

        if (!sameName || item.size != sourceSize) {
          continue;
        }

        if (await _sameContent(
          sourceFile,
          File(item.path),
        )) {
          existing = item;

          break;
        }
      }

      // ====================================
      // JIKA DOKUMEN SUDAH TERSIMPAN
      // ====================================

      if (existing != null) {
        final updated = existing.copyWith(
          lastOpenedAt: now,
        );

        final updatedHistory = [
          updated,
          ...history.where(
            (item) => item.id != updated.id,
          ),
        ];

        await _writeHistory(
          updatedHistory,
        );

        _notifyChanges();

        return updated;
      }

      // ====================================
      // SIMPAN DOKUMEN BARU
      // ====================================

      final directory = await _getPdfDirectory();

      final id = _createId();

      final destinationPath = '${directory.path}'
          '${Platform.pathSeparator}'
          '$id.pdf';

      final destination = File(
        destinationPath,
      );

      final temporaryFile = File(
        '$destinationPath.tmp',
      );

      PdfHistoryItem? savedItem;

      try {
        // Gunakan file sementara agar
        // salinan tidak tercatat sebelum
        // proses penyalinan selesai.

        await sourceFile.copy(
          temporaryFile.path,
        );

        await _validatePdf(
          temporaryFile,
        );

        final copiedSize = await temporaryFile.length();

        if (copiedSize != sourceSize) {
          throw StateError(
            'Salinan dokumen tidak lengkap.',
          );
        }

        await temporaryFile.rename(
          destinationPath,
        );

        final item = PdfHistoryItem(
          id: id,
          name: name,
          path: destinationPath,
          size: copiedSize,
          importedAt: now,
          lastOpenedAt: now,
        );

        final allHistory = [
          item,
          ...history,
        ];

        // ==================================
        // BATASI JUMLAH RIWAYAT
        // ==================================

        final retained = allHistory.take(maxHistory).toList();

        final removed = allHistory.skip(maxHistory).toList();

        // Simpan metadata terlebih dahulu
        // sebelum membersihkan file lama.

        await _writeHistory(retained);

        savedItem = item;

        // ==================================
        // BERSIHKAN DOKUMEN TERLAMA
        // ==================================

        for (final oldItem in removed) {
          await _deleteManagedFile(
            oldItem,
          );
        }

        _notifyChanges();

        return item;
      } catch (_) {
        // Jika penyimpanan gagal, bersihkan
        // file baru yang belum tercatat.

        if (savedItem == null) {
          try {
            if (await temporaryFile.exists()) {
              await temporaryFile.delete();
            }

            if (await destination.exists()) {
              await destination.delete();
            }
          } catch (_) {
            // Kesalahan pembersihan tidak
            // menutupi kesalahan utama.
          }
        }

        rethrow;
      }
    });
  }

  // ========================================
  // AMBIL DOKUMEN BERDASARKAN ID
  // ========================================

  static Future<PdfHistoryItem?> getById(
    String id,
  ) {
    return _runExclusive(() async {
      _checkPlatform();

      final history = await _loadAvailableHistory();

      for (final item in history) {
        if (item.id == id) {
          return item;
        }
      }

      return null;
    });
  }

  // ========================================
  // BUKA KEMBALI DOKUMEN
  //
  // Memperbarui waktu terakhir dibuka
  // dan memindahkan dokumen ke atas.
  // ========================================

  static Future<PdfHistoryItem?> openPdf(
    String id,
  ) {
    return _runExclusive(() async {
      _checkPlatform();

      final history = await _loadAvailableHistory();

      final index = history.indexWhere(
        (item) => item.id == id,
      );

      if (index < 0) {
        return null;
      }

      final existing = history[index];

      await _validatePdf(
        File(existing.path),
      );

      final updated = existing.copyWith(
        lastOpenedAt: DateTime.now(),
      );

      final updatedHistory = [
        updated,
        ...history.where(
          (item) => item.id != id,
        ),
      ];

      await _writeHistory(
        updatedHistory,
      );

      _notifyChanges();

      return updated;
    });
  }

  // ========================================
  // HAPUS SATU DOKUMEN
  //
  // File asli pengguna tetap aman.
  // Hanya salinan internal yang dihapus.
  // ========================================

  static Future<bool> deletePdf(
    String id,
  ) {
    return _runExclusive(() async {
      _checkPlatform();

      final history = await _readHistory();

      final index = history.indexWhere(
        (item) => item.id == id,
      );

      if (index < 0) {
        return false;
      }

      final removed = history[index];

      history.removeAt(index);

      await _writeHistory(history);

      await _deleteManagedFile(
        removed,
      );

      _notifyChanges();

      return true;
    });
  }

  // ========================================
  // HAPUS SELURUH RIWAYAT
  //
  // Tidak menghapus PDF asli yang berada
  // di penyimpanan pengguna.
  // ========================================

  static Future<void> clearHistory() {
    return _runExclusive(() async {
      _checkPlatform();

      await _writeHistory([]);

      final directory = await _getPdfDirectory();

      // Bersihkan seluruh salinan PDF
      // yang dikelola LastSeen.

      await for (final entity in directory.list(
        followLinks: false,
      )) {
        if (entity is! File) {
          continue;
        }

        final name = entity.path.split(Platform.pathSeparator).last;

        final managedFile = RegExp(
          r'^pdf_\d+_\d+\.pdf(\.tmp)?$',
        ).hasMatch(name);

        if (!managedFile) {
          continue;
        }

        try {
          await entity.delete();
        } catch (error) {
          debugPrint(
            'Gagal membersihkan file PDF: $error',
          );
        }
      }

      _notifyChanges();
    });
  }

  // ========================================
  // TOTAL PENYIMPANAN PDF
  //
  // Dapat digunakan pada halaman Settings
  // untuk menghitung ukuran dokumen lokal.
  // ========================================

  static Future<int> getStorageSize() {
    return _runExclusive(() async {
      _checkPlatform();

      final directory = await _getPdfDirectory();

      int total = 0;

      await for (final entity in directory.list(
        followLinks: false,
      )) {
        if (entity is! File) {
          continue;
        }

        final name = entity.path.split(Platform.pathSeparator).last;

        if (!RegExp(
          r'^pdf_\d+_\d+\.pdf(\.tmp)?$',
        ).hasMatch(name)) {
          continue;
        }

        try {
          total += await entity.length();
        } catch (_) {
          // Abaikan file yang tidak
          // dapat diakses.
        }
      }

      return total;
    });
  }

  // ========================================
  // FORMAT TOTAL PENYIMPANAN
  // ========================================

  static Future<String> getFormattedStorageSize() async {
    final bytes = await getStorageSize();

    if (bytes < 1024) {
      return '$bytes B';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }
}
