import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ==============================================
// LASTSEEN - QUIZ HISTORY STORE
// ==============================================
// Service penyimpanan riwayat Quiz secara lokal.
//
// FITUR:
// 1. Menyimpan hasil Quiz yang telah selesai.
// 2. Menyimpan sumber materi Quiz.
// 3. Menyimpan topik Phrasebook.
// 4. Menyimpan tanggal dan waktu penyelesaian.
// 5. Menyimpan jumlah soal.
// 6. Menyimpan jumlah jawaban benar dan salah.
// 7. Menghitung persentase skor.
// 8. Menyimpan detail jawaban pengguna.
// 9. Mencegah penyimpanan sesi ganda.
// 10. Mengurutkan riwayat dari yang terbaru.
// 11. Menghapus riwayat tertentu.
// 12. Menghapus seluruh riwayat Quiz.
// 13. Menghitung statistik Quiz.
// 14. Mendukung listener perubahan data.
// 15. Mendukung penyimpanan offline.
//
// Tidak menggunakan dataset dummy.
// Tidak membutuhkan API atau backend.
// Tidak mengubah LearningStore.
// Tidak mengubah target harian dan streak.
//
// Mengacu pada kebutuhan SRS KF-65.
// ==============================================

// ==============================================
// SUMBER MATERI QUIZ
// ==============================================

enum QuizHistorySource { dictionary, phrasebook }

// ==============================================
// MODEL DETAIL JAWABAN
// ==============================================

@immutable
class QuizHistoryAnswer {
  final String word;

  final String selectedAnswer;

  final String correctAnswer;

  final bool isCorrect;

  const QuizHistoryAnswer({
    required this.word,
    required this.selectedAnswer,
    required this.correctAnswer,
    required this.isCorrect,
  });

  // ==========================================
  // NORMALISASI
  // ==========================================

  static String _normalize(String text) {
    return text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  // ==========================================
  // VALIDASI JAWABAN
  // ==========================================

  bool get isValid {
    if (word.trim().isEmpty ||
        selectedAnswer.trim().isEmpty ||
        correctAnswer.trim().isEmpty) {
      return false;
    }

    final sameAnswer = _normalize(selectedAnswer) == _normalize(correctAnswer);

    return sameAnswer == isCorrect;
  }

  // ==========================================
  // JSON SERIALIZATION
  // ==========================================

  Map<String, dynamic> toJson() {
    return {
      'word': word,
      'selectedAnswer': selectedAnswer,
      'correctAnswer': correctAnswer,
      'isCorrect': isCorrect,
    };
  }

  // ==========================================
  // JSON DESERIALIZATION
  // ==========================================

  factory QuizHistoryAnswer.fromJson(Map<String, dynamic> json) {
    final word = json['word'];

    final selectedAnswer = json['selectedAnswer'];

    final correctAnswer = json['correctAnswer'];

    final isCorrect = json['isCorrect'];

    if (word is! String ||
        selectedAnswer is! String ||
        correctAnswer is! String ||
        isCorrect is! bool) {
      throw const FormatException('Format detail jawaban Quiz tidak valid.');
    }

    final answer = QuizHistoryAnswer(
      word: word.trim(),
      selectedAnswer: selectedAnswer.trim(),
      correctAnswer: correctAnswer.trim(),
      isCorrect: isCorrect,
    );

    if (!answer.isValid) {
      throw const FormatException('Detail jawaban Quiz tidak valid.');
    }

    return answer;
  }
}

// ==============================================
// MODEL RIWAYAT QUIZ
// ==============================================

@immutable
class QuizHistoryItem {
  // ==========================================
  // IDENTITAS SESI
  //
  // Setiap sesi Quiz memiliki ID unik.
  // Digunakan untuk mencegah penyimpanan ganda.
  // ==========================================

  final String id;

  // ==========================================
  // SUMBER QUIZ
  // ==========================================

  final QuizHistorySource source;

  final String? topicId;

  final String? topicName;

  // ==========================================
  // WAKTU PENYELESAIAN
  // ==========================================

  final DateTime completedAt;

  // ==========================================
  // HASIL QUIZ
  // ==========================================

  final int totalQuestions;

  final int correctAnswers;

  // ==========================================
  // DETAIL JAWABAN
  // ==========================================

  final List<QuizHistoryAnswer> answers;

  const QuizHistoryItem({
    required this.id,
    required this.source,
    required this.completedAt,
    required this.totalQuestions,
    required this.correctAnswers,
    this.topicId,
    this.topicName,
    this.answers = const [],
  });

  // ==========================================
  // LABEL SUMBER
  // ==========================================

  String get sourceLabel {
    switch (source) {
      case QuizHistorySource.dictionary:
        return 'Kamus';

      case QuizHistorySource.phrasebook:
        return 'Phrasebook';
    }
  }

  // ==========================================
  // LABEL SUMBER DAN TOPIK
  // ==========================================

  String get fullSourceLabel {
    if (source == QuizHistorySource.dictionary) {
      return 'Kamus';
    }

    final topic = topicName?.trim();

    if (topic == null || topic.isEmpty) {
      return 'Phrasebook';
    }

    return 'Phrasebook · $topic';
  }

  // ==========================================
  // JUMLAH JAWABAN SALAH
  // ==========================================

  int get wrongAnswers {
    if (totalQuestions <= 0 ||
        correctAnswers < 0 ||
        correctAnswers > totalQuestions) {
      return 0;
    }

    return totalQuestions - correctAnswers;
  }

  // ==========================================
  // PROGRESS SKOR
  //
  // Nilai antara 0.0 dan 1.0.
  // ==========================================

  double get progress {
    if (totalQuestions <= 0) {
      return 0.0;
    }

    return (correctAnswers / totalQuestions).clamp(0.0, 1.0).toDouble();
  }

  // ==========================================
  // PERSENTASE SKOR
  // ==========================================

  int get percentage {
    return (progress * 100).round();
  }

  // ==========================================
  // LABEL SKOR
  // ==========================================

  String get scoreLabel {
    return '$correctAnswers/$totalQuestions';
  }

  // ==========================================
  // SKOR SEMPURNA
  // ==========================================

  bool get isPerfectScore {
    return totalQuestions > 0 && correctAnswers == totalQuestions;
  }

  // ==========================================
  // DETAIL JAWABAN SALAH
  // ==========================================

  List<QuizHistoryAnswer> get incorrectAnswers {
    return List.unmodifiable(answers.where((answer) => !answer.isCorrect));
  }

  // ==========================================
  // DAFTAR MATERI YANG SALAH
  //
  // Kompatibel dengan format S11:
  // Kata Inggris = arti Indonesia
  // ==========================================

  List<String> get wrongWords {
    final result = <String>[];

    final seen = <String>{};

    for (final answer in incorrectAnswers) {
      final value =
          '${answer.word} = '
          '${answer.correctAnswer}';

      final normalized = value.trim().toLowerCase().replaceAll(
        RegExp(r'\s+'),
        ' ',
      );

      if (seen.add(normalized)) {
        result.add(value);
      }
    }

    return List.unmodifiable(result);
  }

  // ==========================================
  // FORMAT TANGGAL DAN WAKTU
  //
  // Waktu disesuaikan dengan zona waktu
  // perangkat pengguna.
  // ==========================================

  String get formattedDate {
    final local = completedAt.toLocal();

    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];

    final day = local.day.toString().padLeft(2, '0');

    final month = months[local.month - 1];

    return '$day $month ${local.year}';
  }

  String get formattedTime {
    final local = completedAt.toLocal();

    final hour = local.hour.toString().padLeft(2, '0');

    final minute = local.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  String get formattedDateTime {
    return '$formattedDate · $formattedTime';
  }

  // ==========================================
  // VALIDASI RIWAYAT
  // ==========================================

  bool get isValid {
    if (id.trim().isEmpty) {
      return false;
    }

    if (totalQuestions <= 0) {
      return false;
    }

    if (correctAnswers < 0 || correctAnswers > totalQuestions) {
      return false;
    }

    // Phrasebook harus memiliki topik.

    if (source == QuizHistorySource.phrasebook) {
      if (topicId == null || topicId!.trim().isEmpty) {
        return false;
      }
    }

    // Detail jawaban boleh kosong.
    // Namun jika tersedia, detail harus lengkap.

    if (answers.isNotEmpty) {
      if (answers.length != totalQuestions) {
        return false;
      }

      final correctCount = answers.where((answer) => answer.isCorrect).length;

      if (correctCount != correctAnswers) {
        return false;
      }

      if (answers.any((answer) => !answer.isValid)) {
        return false;
      }
    }

    return true;
  }

  // ==========================================
  // JSON SERIALIZATION
  // ==========================================

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'source': source.name,
      'topicId': topicId,
      'topicName': topicName,
      'completedAt': completedAt.toUtc().toIso8601String(),
      'totalQuestions': totalQuestions,
      'correctAnswers': correctAnswers,
      'answers': answers.map((answer) => answer.toJson()).toList(),
    };
  }

  // ==========================================
  // JSON DESERIALIZATION
  // ==========================================

  factory QuizHistoryItem.fromJson(Map<String, dynamic> json) {
    final id = json['id'];

    final sourceName = json['source'];

    final completedAtValue = json['completedAt'];

    final totalQuestions = json['totalQuestions'];

    final correctAnswers = json['correctAnswers'];

    final topicId = json['topicId'];

    final topicName = json['topicName'];

    if (id is! String ||
        sourceName is! String ||
        completedAtValue is! String ||
        totalQuestions is! int ||
        correctAnswers is! int) {
      throw const FormatException('Format riwayat Quiz tidak valid.');
    }

    if (topicId != null && topicId is! String) {
      throw const FormatException('ID topik Quiz tidak valid.');
    }

    if (topicName != null && topicName is! String) {
      throw const FormatException('Nama topik Quiz tidak valid.');
    }

    // ========================================
    // VALIDASI SUMBER
    // ========================================

    final QuizHistorySource source;

    switch (sourceName) {
      case 'dictionary':
        source = QuizHistorySource.dictionary;
        break;

      case 'phrasebook':
        source = QuizHistorySource.phrasebook;
        break;

      default:
        throw const FormatException('Sumber riwayat Quiz tidak dikenal.');
    }

    // ========================================
    // VALIDASI TANGGAL
    // ========================================

    final completedAt = DateTime.tryParse(completedAtValue);

    if (completedAt == null) {
      throw const FormatException('Waktu penyelesaian Quiz tidak valid.');
    }

    // ========================================
    // MEMUAT DETAIL JAWABAN
    // ========================================

    final rawAnswers = json['answers'];

    final answers = <QuizHistoryAnswer>[];

    if (rawAnswers != null) {
      if (rawAnswers is! List) {
        throw const FormatException('Format daftar jawaban Quiz tidak valid.');
      }

      for (final raw in rawAnswers) {
        if (raw is! Map) {
          throw const FormatException('Format jawaban Quiz tidak valid.');
        }

        answers.add(QuizHistoryAnswer.fromJson(Map<String, dynamic>.from(raw)));
      }
    }

    final result = QuizHistoryItem(
      id: id.trim(),
      source: source,
      topicId: topicId is String ? topicId.trim() : null,
      topicName: topicName is String ? topicName.trim() : null,
      completedAt: completedAt.toUtc(),
      totalQuestions: totalQuestions,
      correctAnswers: correctAnswers,
      answers: List.unmodifiable(answers),
    );

    if (!result.isValid) {
      throw const FormatException('Data hasil Quiz tidak valid.');
    }

    return result;
  }
}

// ==============================================
// MODEL STATISTIK RIWAYAT QUIZ
//
// Menghitung statistik dari riwayat aktual.
// Tidak menggunakan nilai dummy.
// ==============================================

@immutable
class QuizHistorySnapshot {
  final List<QuizHistoryItem> items;

  const QuizHistorySnapshot({required this.items});

  // ==========================================
  // TOTAL SESI QUIZ
  // ==========================================

  int get totalQuizzes {
    return items.length;
  }

  // ==========================================
  // TOTAL SOAL DIKERJAKAN
  // ==========================================

  int get totalQuestions {
    return items.fold<int>(0, (total, item) => total + item.totalQuestions);
  }

  // ==========================================
  // TOTAL JAWABAN BENAR
  // ==========================================

  int get totalCorrectAnswers {
    return items.fold<int>(0, (total, item) => total + item.correctAnswers);
  }

  // ==========================================
  // TOTAL JAWABAN SALAH
  // ==========================================

  int get totalWrongAnswers {
    return items.fold<int>(0, (total, item) => total + item.wrongAnswers);
  }

  // ==========================================
  // RATA-RATA SKOR PER SESI
  // ==========================================

  double get averageScore {
    if (items.isEmpty) {
      return 0.0;
    }

    final total = items.fold<double>(
      0.0,
      (sum, item) => sum + (item.progress * 100),
    );

    return total / items.length;
  }

  int get averagePercentage {
    return averageScore.round();
  }

  // ==========================================
  // AKURASI KESELURUHAN
  //
  // Jumlah seluruh jawaban benar
  // dibagi seluruh soal yang dikerjakan.
  // ==========================================

  int get overallAccuracy {
    final questions = totalQuestions;

    if (questions == 0) {
      return 0;
    }

    return ((totalCorrectAnswers / questions) * 100).round();
  }

  // ==========================================
  // SKOR TERTINGGI
  // ==========================================

  int get highestScore {
    if (items.isEmpty) {
      return 0;
    }

    int highest = 0;

    for (final item in items) {
      if (item.percentage > highest) {
        highest = item.percentage;
      }
    }

    return highest;
  }

  // ==========================================
  // JUMLAH SKOR SEMPURNA
  // ==========================================

  int get perfectScoreCount {
    return items.where((item) => item.isPerfectScore).length;
  }

  // ==========================================
  // JUMLAH QUIZ KAMUS
  // ==========================================

  int get dictionaryQuizCount {
    return items
        .where((item) => item.source == QuizHistorySource.dictionary)
        .length;
  }

  // ==========================================
  // JUMLAH QUIZ PHRASEBOOK
  // ==========================================

  int get phrasebookQuizCount {
    return items
        .where((item) => item.source == QuizHistorySource.phrasebook)
        .length;
  }

  // ==========================================
  // HASIL QUIZ TERBARU
  // ==========================================

  QuizHistoryItem? get latestQuiz {
    QuizHistoryItem? latest;

    for (final item in items) {
      if (latest == null || item.completedAt.isAfter(latest.completedAt)) {
        latest = item;
      }
    }

    return latest;
  }

  bool get isEmpty => items.isEmpty;

  bool get isNotEmpty => items.isNotEmpty;
}

// ==============================================
// QUIZ HISTORY STORE
// ==============================================

class QuizHistoryStore {
  const QuizHistoryStore._();

  // ==========================================
  // SHARED PREFERENCES KEY
  // ==========================================

  static const String _storageKey = 'lastseen_quiz_history_v1';

  // ==========================================
  // SHARED PREFERENCES ASYNC
  // ==========================================

  static final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  // ==========================================
  // LISTENER PERUBAHAN
  //
  // Digunakan S08 agar tampilan riwayat
  // diperbarui ketika data berubah.
  // ==========================================

  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static void _notifyChanges() {
    changes.value++;
  }

  // ==========================================
  // SERIALIZED OPERATION QUEUE
  //
  // Mencegah operasi penyimpanan dan
  // penghapusan berjalan bersamaan.
  //
  // Menghindari kehilangan data akibat
  // read-modify-write yang bertabrakan.
  // ==========================================

  static Future<void> _operationQueue = Future<void>.value();

  static Future<T> _runExclusive<T>(Future<T> Function() operation) {
    final result = _operationQueue.then<T>((_) => operation());

    _operationQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );

    return result;
  }

  // ==========================================
  // PEMBUAT ID SESI
  //
  // ID dibuat satu kali untuk setiap sesi.
  //
  // Gunakan ID yang sama ketika mencoba
  // menyimpan ulang hasil sesi tersebut.
  // ==========================================

  static int _sessionCounter = 0;

  static String createSessionId() {
    final timestamp = DateTime.now().microsecondsSinceEpoch;

    _sessionCounter++;

    return 'quiz_${timestamp}_$_sessionCounter';
  }

  // ==========================================
  // URUTKAN RIWAYAT
  //
  // Riwayat terbaru ditampilkan terlebih dahulu.
  // ==========================================

  static void _sortHistory(List<QuizHistoryItem> items) {
    items.sort((a, b) {
      final comparison = b.completedAt.compareTo(a.completedAt);

      if (comparison != 0) {
        return comparison;
      }

      return b.id.compareTo(a.id);
    });
  }

  // ==========================================
  // MEMBACA RIWAYAT INTERNAL
  //
  // Jangan menghapus atau menimpa data
  // apabila JSON rusak.
  //
  // Kesalahan diteruskan kepada pemanggil
  // agar dapat ditangani oleh UI.
  // ==========================================

  static Future<List<QuizHistoryItem>> _readHistory() async {
    final raw = await _preferences.getString(_storageKey);

    if (raw == null) {
      return <QuizHistoryItem>[];
    }

    if (raw.trim().isEmpty) {
      throw const FormatException('Data riwayat Quiz kosong atau rusak.');
    }

    final decoded = jsonDecode(raw);

    if (decoded is! List) {
      throw const FormatException(
        'Format penyimpanan riwayat Quiz tidak valid.',
      );
    }

    final items = <QuizHistoryItem>[];

    final seenIds = <String>{};

    for (final entry in decoded) {
      if (entry is! Map) {
        throw const FormatException('Format item riwayat Quiz tidak valid.');
      }

      final item = QuizHistoryItem.fromJson(Map<String, dynamic>.from(entry));

      if (!seenIds.add(item.id)) {
        throw const FormatException('Terdapat ID sesi Quiz ganda.');
      }

      items.add(item);
    }

    _sortHistory(items);

    return items;
  }

  // ==========================================
  // MENULIS RIWAYAT INTERNAL
  // ==========================================

  static Future<void> _writeHistory(List<QuizHistoryItem> items) async {
    final seenIds = <String>{};

    for (final item in items) {
      if (!item.isValid) {
        throw ArgumentError('Riwayat Quiz tidak valid.');
      }

      if (!seenIds.add(item.id)) {
        throw StateError('ID sesi Quiz tidak boleh ganda.');
      }
    }

    final json = items.map((item) => item.toJson()).toList();

    final encoded = jsonEncode(json);

    await _preferences.setString(_storageKey, encoded);

    _notifyChanges();
  }

  // ==========================================
  // MEMUAT SELURUH RIWAYAT
  // ==========================================

  static Future<List<QuizHistoryItem>> load() {
    return _runExclusive(() async {
      final items = await _readHistory();

      return List.unmodifiable(items);
    });
  }

  // ==========================================
  // MEMUAT STATISTIK
  // ==========================================

  static Future<QuizHistorySnapshot> getSnapshot() async {
    final items = await load();

    return QuizHistorySnapshot(items: items);
  }

  // ==========================================
  // JUMLAH RIWAYAT
  // ==========================================

  static Future<int> getCount() async {
    final items = await load();

    return items.length;
  }

  // ==========================================
  // RIWAYAT BERDASARKAN ID
  // ==========================================

  static Future<QuizHistoryItem?> getById(String id) async {
    final normalized = id.trim();

    if (normalized.isEmpty) {
      return null;
    }

    final items = await load();

    for (final item in items) {
      if (item.id == normalized) {
        return item;
      }
    }

    return null;
  }

  // ==========================================
  // MEMERIKSA SESI SUDAH DISIMPAN
  // ==========================================

  static Future<bool> contains(String id) async {
    return await getById(id) != null;
  }

  // ==========================================
  // VALIDASI DAN SALIN DATA SESI
  //
  // Membuat salinan immutable sebelum
  // disimpan agar data tidak berubah
  // ketika operasi asynchronous berjalan.
  // ==========================================

  static QuizHistoryItem _prepareItem(QuizHistoryItem item) {
    return QuizHistoryItem.fromJson(item.toJson());
  }

  // ==========================================
  // MENYIMPAN HASIL QUIZ
  //
  // Jika ID yang sama sudah tersimpan
  // dengan isi yang sama, kembalikan data lama.
  //
  // Tidak membuat riwayat ganda.
  //
  // Jika ID sama tetapi isi berbeda,
  // hentikan penyimpanan untuk mencegah
  // hasil sesi lama tertimpa.
  // ==========================================

  static Future<QuizHistoryItem> saveResult(QuizHistoryItem item) async {
    final prepared = _prepareItem(item);

    return _runExclusive(() async {
      final items = await _readHistory();

      for (final existing in items) {
        if (existing.id != prepared.id) {
          continue;
        }

        final existingJson = jsonEncode(existing.toJson());

        final preparedJson = jsonEncode(prepared.toJson());

        if (existingJson != preparedJson) {
          throw StateError(
            'ID sesi Quiz sudah digunakan '
            'untuk hasil yang berbeda.',
          );
        }

        return existing;
      }

      items.add(prepared);

      _sortHistory(items);

      await _writeHistory(items);

      return prepared;
    });
  }

  // ==========================================
  // RIWAYAT BERDASARKAN SUMBER
  // ==========================================

  static Future<List<QuizHistoryItem>> getBySource(
    QuizHistorySource source,
  ) async {
    final items = await load();

    return List.unmodifiable(items.where((item) => item.source == source));
  }

  // ==========================================
  // RIWAYAT BERDASARKAN TOPIK PHRASEBOOK
  // ==========================================

  static Future<List<QuizHistoryItem>> getByTopic(String topicId) async {
    final normalized = topicId.trim();

    if (normalized.isEmpty) {
      return const [];
    }

    final items = await load();

    return List.unmodifiable(
      items.where(
        (item) =>
            item.source == QuizHistorySource.phrasebook &&
            item.topicId == normalized,
      ),
    );
  }

  // ==========================================
  // MEMUAT HASIL TERBARU
  // ==========================================

  static Future<List<QuizHistoryItem>> getRecent({int limit = 5}) async {
    if (limit <= 0) {
      return const [];
    }

    final items = await load();

    return List.unmodifiable(items.take(limit));
  }

  // ==========================================
  // MENCARI RIWAYAT QUIZ
  //
  // Pencarian berdasarkan:
  // - Sumber Quiz.
  // - Nama topik.
  // - Tanggal.
  // - Kosakata.
  //
  // Pencarian bersifat lokal.
  // ==========================================

  static Future<List<QuizHistoryItem>> search(String query) async {
    final normalized = query.trim().toLowerCase();

    final items = await load();

    if (normalized.isEmpty) {
      return items;
    }

    final results = items.where((item) {
      if (item.fullSourceLabel.toLowerCase().contains(normalized)) {
        return true;
      }

      if (item.formattedDateTime.toLowerCase().contains(normalized)) {
        return true;
      }

      return item.answers.any(
        (answer) =>
            answer.word.toLowerCase().contains(normalized) ||
            answer.correctAnswer.toLowerCase().contains(normalized),
      );
    });

    return List.unmodifiable(results);
  }

  // ==========================================
  // MENGHAPUS SATU RIWAYAT QUIZ
  // ==========================================

  static Future<bool> deleteResult(String id) {
    final normalized = id.trim();

    if (normalized.isEmpty) {
      return Future<bool>.value(false);
    }

    return _runExclusive(() async {
      final items = await _readHistory();

      final previousLength = items.length;

      items.removeWhere((item) => item.id == normalized);

      if (items.length == previousLength) {
        return false;
      }

      await _writeHistory(items);

      return true;
    });
  }

  // ==========================================
  // MENGHAPUS SELURUH RIWAYAT QUIZ
  //
  // Hanya menghapus data Quiz.
  //
  // Tidak menghapus:
  // - Kosakata Library.
  // - Target harian.
  // - Streak belajar.
  // - Riwayat PDF.
  // - Pengaturan aplikasi.
  // ==========================================

  static Future<void> clearHistory() {
    return _runExclusive(() async {
      await _preferences.remove(_storageKey);

      _notifyChanges();
    });
  }

  // ==========================================
  // UKURAN DATA RIWAYAT
  //
  // Menghitung ukuran JSON yang disimpan.
  // Bukan ukuran database atau storage
  // aplikasi secara keseluruhan.
  // ==========================================

  static Future<int> getStorageSize() {
    return _runExclusive(() async {
      final raw = await _preferences.getString(_storageKey);

      if (raw == null) {
        return 0;
      }

      return utf8.encode(raw).length;
    });
  }

  // ==========================================
  // FORMAT UKURAN DATA
  // ==========================================

  static Future<String> getFormattedStorageSize() async {
    final bytes = await getStorageSize();

    if (bytes < 1024) {
      return '$bytes B';
    }

    final kb = bytes / 1024;

    if (kb < 1024) {
      return '${kb.toStringAsFixed(1)} KB';
    }

    final mb = kb / 1024;

    return '${mb.toStringAsFixed(2)} MB';
  }
}
