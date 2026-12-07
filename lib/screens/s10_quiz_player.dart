import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../nav.dart';
import '../services/settings_store.dart';
import '../theme/theme_extensions.dart';
import '../widgets/bottom_nav.dart';

import 's09_quiz_setup.dart';
import 's11_quiz_result.dart';

// ==============================================
// LASTSEEN - SMART QUIZ PLAYER
// ==============================================
// 1. Pertanyaan dari Kamus dan Phrasebook.
// 2. Pilihan ganda sesuai SRS.
// 3. Jumlah soal mengikuti pengaturan S09.
// 4. Jawaban benar dan pengecoh diacak.
// 5. Umpan balik setiap jawaban.
// 6. Skor dan jawaban salah berdasarkan aktivitas.
// 7. Tidak menggunakan data dummy.
// 8. Font mengikuti tema global LastSeen.
// 9. Mendukung Light Mode dan Dark Mode.
//
// UPDATE:
// - Scroll otomatis saat pergantian pertanyaan.
// - Haptic feedback mengikuti SettingsStore.
// - Validasi pilihan A, B, C, D.
// - Pencegahan interaksi ketika dialog terbuka.
// - Dialog keluar mendukung scroll.
// - Aksesibilitas jawaban benar dan salah.
// - Pencegahan penyelesaian Quiz ganda.
//
// Desain utama tetap dipertahankan.
// ==============================================

// ==============================================
// MATERI QUIZ
// ==============================================

class QuizMaterial {
  final String id;
  final String english;
  final String indonesia;

  const QuizMaterial({
    required this.id,
    required this.english,
    required this.indonesia,
  });
}

// ==============================================
// MODEL PERTANYAAN
// ==============================================

class QuizQuestion {
  final String prompt;
  final List<(String, String)> answers;
  final String correct;
  final String word;
  final String meaning;

  const QuizQuestion({
    required this.prompt,
    required this.answers,
    required this.correct,
    this.word = '',
    this.meaning = '',
  });

  String get correctAnswer {
    for (final answer in answers) {
      if (answer.$1 == correct) {
        return answer.$2;
      }
    }

    return '';
  }
}

// ==============================================
// MODEL RIWAYAT JAWABAN
// ==============================================

class QuizAnswerRecord {
  final QuizQuestion question;
  final String selectedAnswer;

  const QuizAnswerRecord({
    required this.question,
    required this.selectedAnswer,
  });

  bool get isCorrect {
    return selectedAnswer == question.correct;
  }

  String get selectedAnswerText {
    for (final answer in question.answers) {
      if (answer.$1 == selectedAnswer) {
        return answer.$2;
      }
    }

    return '';
  }
}

// ==============================================
// GENERATOR PERTANYAAN
// ==============================================

class QuizQuestionGenerator {
  const QuizQuestionGenerator._();

  static String _normalize(String text) {
    return text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  // Mengambil materi valid.
  // Kata yang memiliki arti berbeda dalam
  // sumber yang sama dilewati agar tidak ambigu.

  static List<QuizMaterial> prepareMaterials(List<QuizMaterial> materials) {
    final grouped = <String, List<QuizMaterial>>{};

    for (final material in materials) {
      final english = material.english.trim();
      final indonesia = material.indonesia.trim();

      if (english.isEmpty || indonesia.isEmpty) {
        continue;
      }

      final key = _normalize(english);

      grouped.putIfAbsent(key, () => <QuizMaterial>[]);

      grouped[key]!.add(
        QuizMaterial(id: material.id, english: english, indonesia: indonesia),
      );
    }

    final valid = <QuizMaterial>[];

    for (final group in grouped.values) {
      final meanings = group
          .map((material) => _normalize(material.indonesia))
          .toSet();

      // Jangan membuat pertanyaan ambigu.

      if (meanings.length != 1) {
        continue;
      }

      valid.add(group.first);
    }

    return valid;
  }

  // ============================================
  // JUMLAH SOAL YANG DAPAT DIBUAT
  //
  // Gunakan fungsi ini saat integrasi S09
  // agar jumlah materi yang ditampilkan
  // berdasarkan materi valid.
  // ============================================

  static int availableQuestionCount(List<QuizMaterial> materials) {
    final valid = prepareMaterials(materials);

    final uniqueMeanings = valid
        .map((material) => _normalize(material.indonesia))
        .toSet();

    // Dibutuhkan minimal empat arti berbeda
    // untuk satu jawaban benar dan tiga pengecoh.

    if (uniqueMeanings.length < 4) {
      return 0;
    }

    return valid.length;
  }

  // ============================================
  // MEMBUAT PERTANYAAN
  // ============================================

  static List<QuizQuestion> generate({
    required List<QuizMaterial> materials,
    required QuizSetupSelection selection,
    Random? random,
  }) {
    final rng = random ?? Random();

    if (selection.questionCount <= 0) {
      throw ArgumentError('Jumlah soal harus lebih dari nol.');
    }

    // Phrasebook harus memiliki topik.

    if (selection.source == QuizSource.phrasebook &&
        (selection.topicId == null || selection.topicId!.trim().isEmpty)) {
      throw ArgumentError('Topik Phrasebook belum dipilih.');
    }

    final valid = prepareMaterials(materials);

    if (valid.length < selection.questionCount) {
      throw StateError('Materi soal tidak mencukupi.');
    }

    // Arti unik untuk membuat pengecoh.

    final meanings = <String, String>{};

    for (final material in valid) {
      meanings.putIfAbsent(
        _normalize(material.indonesia),
        () => material.indonesia,
      );
    }

    if (meanings.length < 4) {
      throw StateError('Diperlukan minimal empat arti yang berbeda.');
    }

    final shuffledMaterials = List<QuizMaterial>.of(valid)..shuffle(rng);

    final selectedMaterials = shuffledMaterials
        .take(selection.questionCount)
        .toList();

    final questions = <QuizQuestion>[];

    const letters = ['A', 'B', 'C', 'D'];

    for (final material in selectedMaterials) {
      final correctMeaning = _normalize(material.indonesia);

      final distractors =
          meanings.entries
              .where((entry) => entry.key != correctMeaning)
              .map((entry) => entry.value)
              .toList()
            ..shuffle(rng);

      final options = <String>[material.indonesia, ...distractors.take(3)]
        ..shuffle(rng);

      final answers = <(String, String)>[];

      String? correctLetter;

      for (int i = 0; i < options.length; i++) {
        final label = letters[i];
        final answer = options[i];

        answers.add((label, answer));

        if (_normalize(answer) == correctMeaning) {
          correctLetter = label;
        }
      }

      if (correctLetter == null) {
        throw StateError('Jawaban benar tidak ditemukan.');
      }

      questions.add(
        QuizQuestion(
          prompt: selection.source == QuizSource.dictionary
              ? 'Apa arti kata atau frasa berikut?'
              : 'Apa terjemahan frasa berikut?',
          word: material.english,
          meaning: material.indonesia,
          answers: List.unmodifiable(answers),
          correct: correctLetter,
        ),
      );
    }

    return List.unmodifiable(questions);
  }
}

// ==============================================
// HALAMAN QUIZ PLAYER
// ==============================================

class S10QuizPlayer extends StatefulWidget {
  final List<QuizQuestion> questions;
  final QuizSetupSelection? selection;
  final String? topicName;

  const S10QuizPlayer({
    super.key,
    this.questions = const [],
    this.selection,
    this.topicName,
  });

  @override
  State<S10QuizPlayer> createState() => _S10QuizPlayerState();
}

// ==============================================
// STATE
// ==============================================

class _S10QuizPlayerState extends State<S10QuizPlayer> {
  // ==========================================
  // SISTEM TEMA TERPUSAT
  // ==========================================

  AppThemeColors get colors => context.appColors;

  // ==========================================
  // SCROLL CONTROLLER
  //
  // Mengembalikan halaman ke posisi atas
  // ketika pengguna melanjutkan pertanyaan.
  // ==========================================

  final ScrollController _scrollController = ScrollController();

  // ==========================================
  // TYPOGRAPHY
  // ==========================================

  TextStyle get pageTitleStyle => TextStyle(
    color: colors.ink,
    fontSize: 27,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.9,
  );

  TextStyle get subtitleStyle =>
      TextStyle(color: colors.muted, fontSize: 13, height: 1.4);

  TextStyle get itemTitleStyle =>
      TextStyle(color: colors.ink, fontSize: 15, fontWeight: FontWeight.w800);

  // ==========================================
  // DATA SESI QUIZ
  // ==========================================

  late final List<QuizQuestion> _questions;

  final List<QuizAnswerRecord> _answerHistory = [];

  int _index = 0;

  String? _selected;

  bool _finishing = false;
  bool _confirmingExit = false;
  bool _allowExit = false;

  String? _sessionError;

  // ==========================================
  // GETTER
  // ==========================================

  bool get _hasQuestions => _questions.isNotEmpty;

  int get _total => _questions.length;

  int get _answeredCount => _answerHistory.length;

  int get _score {
    return _answerHistory.where((answer) => answer.isCorrect).length;
  }

  int get _wrongCount {
    return _answerHistory.where((answer) => !answer.isCorrect).length;
  }

  QuizQuestion get _question {
    return _questions[_index];
  }

  bool get _isLast {
    return _index == _total - 1;
  }

  bool get _hasAnswered {
    return _selected != null;
  }

  bool get _isCorrect {
    return _selected == _question.correct;
  }

  double get _progress {
    if (_total == 0) return 0;

    return (_answeredCount / _total).clamp(0.0, 1.0).toDouble();
  }

  // ==========================================
  // VALIDASI INTERAKSI
  // ==========================================

  bool get _interactionLocked {
    return _finishing || _confirmingExit || _allowExit;
  }

  bool get _canSelectAnswer {
    return _hasQuestions &&
        _sessionError == null &&
        !_hasAnswered &&
        !_interactionLocked;
  }

  bool get _canContinue {
    return _hasQuestions &&
        _sessionError == null &&
        _hasAnswered &&
        !_interactionLocked;
  }

  // ==========================================
  // LABEL SUMBER MATERI
  // ==========================================

  String get _sourceLabel {
    final source = widget.selection?.source;

    if (source == QuizSource.phrasebook) {
      final topicName = widget.topicName?.trim();

      if (topicName != null && topicName.isNotEmpty) {
        return 'Phrasebook · $topicName';
      }

      return 'Phrasebook';
    }

    if (source == QuizSource.dictionary) {
      return 'Kamus';
    }

    return 'Latihan pilihan ganda';
  }

  // ==========================================
  // INIT STATE
  // ==========================================

  @override
  void initState() {
    super.initState();

    _questions = List.unmodifiable(
      widget.questions.map(
        (question) => QuizQuestion(
          prompt: question.prompt,
          word: question.word,
          meaning: question.meaning,
          correct: question.correct,
          answers: List.unmodifiable(question.answers),
        ),
      ),
    );

    _validateSession();
  }

  // ==========================================
  // DISPOSE
  // ==========================================

  @override
  void dispose() {
    _scrollController.dispose();

    super.dispose();
  }

  // ==========================================
  // NORMALISASI TEKS
  // ==========================================

  String _normalize(String text) {
    return text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  // ==========================================
  // VALIDASI SESI
  //
  // Memastikan:
  // - Materi tidak kosong.
  // - Jumlah sesuai konfigurasi S09.
  // - Pertanyaan memiliki teks.
  // - Jawaban berjumlah empat.
  // - Label harus A, B, C, D.
  // - Tidak ada pilihan jawaban ganda.
  // - Hanya terdapat satu jawaban benar.
  // ==========================================

  void _validateSession() {
    if (_questions.isEmpty) {
      _sessionError = 'Materi soal belum tersedia.';

      return;
    }

    final selection = widget.selection;

    final expectedCount = selection?.questionCount;

    if (expectedCount != null && expectedCount != _questions.length) {
      _sessionError =
          'Jumlah soal tidak sesuai '
          'dengan konfigurasi quiz.';

      return;
    }

    if (selection?.source == QuizSource.phrasebook &&
        (selection?.topicId == null || selection!.topicId!.trim().isEmpty)) {
      _sessionError = 'Topik Phrasebook belum tersedia.';

      return;
    }

    const expectedLetters = {'A', 'B', 'C', 'D'};

    for (final question in _questions) {
      if (question.prompt.trim().isEmpty || question.answers.length != 4) {
        _sessionError = 'Format pertanyaan tidak valid.';

        return;
      }

      final letters = question.answers.map((answer) => answer.$1).toSet();

      final uniqueAnswers = question.answers
          .map((answer) => _normalize(answer.$2))
          .toSet();

      final correctCount = question.answers
          .where((answer) => answer.$1 == question.correct)
          .length;

      final hasEmptyAnswer = question.answers.any(
        (answer) => answer.$1.trim().isEmpty || answer.$2.trim().isEmpty,
      );

      final validLetters =
          letters.length == expectedLetters.length &&
          letters.containsAll(expectedLetters);

      if (!validLetters ||
          uniqueAnswers.length != 4 ||
          correctCount != 1 ||
          hasEmptyAnswer) {
        _sessionError = 'Pilihan jawaban tidak valid.';

        return;
      }

      // Jika arti asli diberikan, pastikan
      // jawaban benar sesuai dengan arti tersebut.

      if (question.meaning.trim().isNotEmpty &&
          _normalize(question.meaning) != _normalize(question.correctAnswer)) {
        _sessionError =
            'Jawaban benar tidak sesuai '
            'dengan materi soal.';

        return;
      }
    }
  }

  // ==========================================
  // HAPTIC FEEDBACK
  //
  // Mengikuti pengaturan pengguna.
  //
  // Jawaban benar: getaran ringan.
  // Jawaban salah: getaran sedang.
  //
  // Kegagalan getaran tidak mengganggu Quiz.
  // ==========================================

  Future<void> _playAnswerFeedback({required bool correct}) async {
    if (!SettingsStore.notifier.value.hapticFeedback) {
      return;
    }

    try {
      if (correct) {
        await HapticFeedback.lightImpact();
      } else {
        await HapticFeedback.mediumImpact();
      }
    } catch (error) {
      debugPrint('Haptic feedback Quiz tidak tersedia: $error');
    }
  }

  // ==========================================
  // SCROLL KE ATAS
  //
  // Tunggu tampilan soal baru selesai dibangun.
  //
  // Menggunakan jumpTo agar pengguna langsung
  // melihat pertanyaan berikutnya.
  // ==========================================

  void _scrollToTop() {
    final questionIndex = _index;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _finishing ||
          _allowExit ||
          questionIndex != _index ||
          !_scrollController.hasClients) {
        return;
      }

      _scrollController.jumpTo(_scrollController.position.minScrollExtent);
    });
  }

  // ==========================================
  // PILIH JAWABAN
  // ==========================================

  void _selectAnswer(String option) {
    if (!_canSelectAnswer) {
      return;
    }

    final validOption = _question.answers.any((answer) => answer.$1 == option);

    if (!validOption) return;

    final correct = option == _question.correct;

    setState(() {
      _selected = option;

      _answerHistory.add(
        QuizAnswerRecord(question: _question, selectedAnswer: option),
      );
    });

    // Getaran dijalankan setelah jawaban
    // berhasil dicatat.

    unawaited(_playAnswerFeedback(correct: correct));
  }

  // ==========================================
  // JAWABAN SALAH AKTUAL
  // ==========================================

  List<String> _getWrongWords() {
    return _answerHistory.where((answer) => !answer.isCorrect).map((answer) {
      final question = answer.question;

      final word = question.word.trim().isEmpty
          ? question.prompt
          : question.word;

      return '$word = ${question.correctAnswer}';
    }).toList();
  }

  // ==========================================
  // LANJUT KE PERTANYAAN BERIKUTNYA
  // ==========================================

  void _nextQuestion() {
    if (!_canContinue) {
      return;
    }

    if (_isLast) {
      _finishQuiz();

      return;
    }

    setState(() {
      _index++;
      _selected = null;
    });

    // Kembali ke atas setelah soal berubah.

    _scrollToTop();
  }

  // ==========================================
  // SELESAIKAN QUIZ
  //
  // Quiz hanya dapat diselesaikan apabila
  // seluruh pertanyaan telah dijawab.
  //
  // Skor berasal dari jawaban aktual.
  // ==========================================

  void _finishQuiz() {
    if (_interactionLocked ||
        _sessionError != null ||
        !_hasQuestions ||
        !_isLast ||
        !_hasAnswered ||
        _answeredCount != _total) {
      return;
    }

    final score = _score;
    final total = _total;

    final wrongWords = List<String>.unmodifiable(_getWrongWords());

    setState(() {
      _finishing = true;
      _allowExit = true;
    });

    try {
      // Gunakan pushReplacement agar sesi
      // yang selesai tidak dapat dijawab ulang.

      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              S11QuizResult(score: score, total: total, wrongWords: wrongWords),
        ),
      );
    } catch (error) {
      debugPrint('Gagal membuka hasil Quiz: $error');

      if (!mounted) return;

      setState(() {
        _finishing = false;
        _allowExit = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Hasil Quiz belum dapat dibuka. '
            'Silakan coba lagi.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // ==========================================
  // KONFIRMASI KELUAR QUIZ
  //
  // Mencegah dialog ganda.
  // Mengunci pilihan jawaban dan tombol Lanjut.
  // Mendukung scroll pada layar kecil.
  // ==========================================

  Future<void> _requestExit({int? targetTab}) async {
    if (!mounted || _interactionLocked) {
      return;
    }

    setState(() {
      _confirmingExit = true;
    });

    try {
      final shouldExit = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          final dialogColors = dialogContext.appColors;

          return AlertDialog(
            backgroundColor: dialogColors.surface,
            surfaceTintColor: dialogColors.transparent,

            // Mencegah overflow pada layar kecil.
            scrollable: true,

            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),

            contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 10),

            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: dialogColors.errorBackground,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.logout_rounded,
                    color: dialogColors.error,
                    size: 30,
                  ),
                ),

                const SizedBox(height: 18),

                Text(
                  'Keluar dari Quiz?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: dialogColors.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),

                const SizedBox(height: 10),

                Text(
                  'Sesi quiz belum selesai. '
                  'Jawaban pada sesi ini '
                  'tidak akan disimpan.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: dialogColors.muted,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),

                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(dialogContext).pop(false);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: dialogColors.brandPrimary,
                      foregroundColor: dialogColors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    child: const Text(
                      'Lanjutkan Quiz',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 5),

                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: Text(
                    'Keluar',
                    style: TextStyle(
                      color: dialogColors.error,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );

      if (!mounted || shouldExit != true) {
        return;
      }

      setState(() {
        _allowExit = true;
      });

      // Tunggu PopScope menggunakan nilai terbaru.

      await WidgetsBinding.instance.endOfFrame;

      if (!mounted) return;

      if (targetTab != null) {
        openTab(context, targetTab);

        return;
      }

      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        openTab(context, 2);
      }
    } catch (error) {
      debugPrint('Gagal keluar dari Quiz: $error');

      if (mounted) {
        setState(() {
          _allowExit = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tidak dapat keluar dari Quiz.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _confirmingExit = false;

          // Jika route masih aktif, izinkan
          // pengguna melanjutkan sesi kembali.

          if (ModalRoute.of(context)?.isCurrent == true) {
            _allowExit = false;
          }
        });
      }
    }
  }

  // ==========================================
  // KEMBALI KE SETUP
  // ==========================================

  void _backToSetup() {
    if (_interactionLocked) return;

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      openTab(context, 2);
    }
  }

  // ==========================================
  // CARD SHADOW
  // ==========================================

  List<BoxShadow> get _cardShadow => [
    BoxShadow(
      color: colors.muted.withValues(alpha: 0.10),
      blurRadius: 20,
      offset: const Offset(0, 7),
    ),
  ];

  // ==========================================
  // HEADER SMART QUIZ
  // ==========================================

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          elevation: 2,
          shadowColor: colors.muted.withValues(alpha: 0.09),
          child: InkWell(
            onTap: _interactionLocked
                ? null
                : () {
                    if (_sessionError != null) {
                      _backToSetup();
                    } else {
                      _requestExit();
                    }
                  },
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              width: 49,
              height: 49,
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: colors.ink,
                size: 23,
              ),
            ),
          ),
        ),

        const SizedBox(width: 14),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Smart Quiz', style: pageTitleStyle),

              const SizedBox(height: 4),

              Text(
                _sourceLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: subtitleStyle,
              ),
            ],
          ),
        ),

        // ==================================
        // SKOR QUIZ
        // ==================================
        if (_hasQuestions && _sessionError == null)
          Semantics(
            label: 'Skor $_score',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(
                color: colors.selected,
                borderRadius: BorderRadius.circular(19),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.stars_rounded, color: colors.primary, size: 19),

                  const SizedBox(width: 5),

                  Text(
                    '$_score',
                    style: TextStyle(
                      color: colors.primary,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ==========================================
  // PROGRESS QUIZ
  // ==========================================

  Widget _buildProgressCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.border),
        boxShadow: _cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Progress Quiz', style: itemTitleStyle)),

              Text(
                '$_answeredCount / $_total',
                style: TextStyle(
                  color: colors.primary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),

          const SizedBox(height: 13),

          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: _progress),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) {
                final progressColors = context.appColors;

                return LinearProgressIndicator(
                  value: value,
                  minHeight: 9,
                  semanticsLabel: 'Progres Quiz',
                  semanticsValue: '$_answeredCount dari $_total soal',
                  backgroundColor: progressColors.selected,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    progressColors.primary,
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 15),

          Wrap(
            spacing: 17,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // ==================================
              // JUMLAH JAWABAN BENAR
              // ==================================

              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    color: colors.success,
                    size: 17,
                  ),

                  const SizedBox(width: 6),

                  Text(
                    '$_score benar',
                    style: TextStyle(
                      color: colors.success,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),

              // ==================================
              // JUMLAH JAWABAN SALAH
              // ==================================
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cancel_rounded, color: colors.error, size: 17),

                  const SizedBox(width: 6),

                  Text(
                    '$_wrongCount salah',
                    style: TextStyle(
                      color: colors.error,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // KARTU PERTANYAAN
  // ==========================================

  Widget _buildQuestionCard() {
    final displayWord = _question.word.trim().isEmpty
        ? _question.prompt
        : _question.word;

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: colors.primaryGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: colors.brandSecondary.withValues(alpha: 0.20),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // ==================================
          // DEKORASI LINGKARAN ATAS
          // ==================================

          Positioned(
            top: -65,
            right: -55,
            child: Container(
              width: 195,
              height: 195,
              decoration: BoxDecoration(
                color: colors.white.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
            ),
          ),

          // ==================================
          // DEKORASI LINGKARAN BAWAH
          // ==================================
          Positioned(
            bottom: -90,
            left: -45,
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                color: colors.white.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(23),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'PERTANYAAN ${_index + 1}'
                          ' / $_total',
                          style: TextStyle(
                            color: colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: 8),

                    const Spacer(),

                    Icon(
                      Icons.auto_awesome_rounded,
                      color: colors.white,
                      size: 25,
                    ),
                  ],
                ),

                const SizedBox(height: 22),

                if (_question.word.trim().isNotEmpty) ...[
                  Text(
                    _question.prompt,
                    style: TextStyle(
                      color: colors.white.withValues(alpha: 0.88),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),

                  const SizedBox(height: 12),
                ],

                Text(
                  displayWord,
                  style: TextStyle(
                    color: colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    height: 1.25,
                  ),
                ),

                const SizedBox(height: 16),

                Text(
                  'ENGLISH → INDONESIA',
                  style: TextStyle(
                    color: colors.white.withValues(alpha: 0.82),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // PILIHAN JAWABAN
  // ==========================================

  Widget _buildAnswerTile((String, String) answer) {
    final (letter, label) = answer;

    final revealed = _hasAnswered;

    final isCorrect = letter == _question.correct;

    final isSelected = letter == _selected;

    final enabled = _canSelectAnswer;

    // ======================================
    // WARNA DEFAULT PILIHAN JAWABAN
    // ======================================

    Color cardColor = colors.surface;
    Color borderColor = colors.border;

    Color letterBackground = colors.selected;
    Color letterColor = colors.primary;

    Color answerColor = colors.ink;

    IconData? trailingIcon;
    Color trailingColor = colors.muted;

    String semanticLabel = 'Pilihan $letter, $label';

    // ======================================
    // JAWABAN BENAR
    // ======================================

    if (revealed && isCorrect) {
      cardColor = colors.successBackground;

      borderColor = colors.success;

      letterBackground = colors.success;

      letterColor = context.isDarkMode ? colors.background : colors.white;

      answerColor = colors.success;

      trailingIcon = Icons.check_circle_rounded;

      trailingColor = colors.success;

      semanticLabel = '$semanticLabel, jawaban benar';

      if (isSelected) {
        semanticLabel = '$semanticLabel, jawaban yang dipilih';
      }
    }
    // ======================================
    // JAWABAN SALAH
    // ======================================
    else if (revealed && isSelected) {
      cardColor = colors.errorBackground;

      borderColor = colors.error;

      letterBackground = colors.error;

      letterColor = context.isDarkMode ? colors.background : colors.white;

      answerColor = colors.error;

      trailingIcon = Icons.cancel_rounded;

      trailingColor = colors.error;

      semanticLabel = '$semanticLabel, jawaban yang dipilih, salah';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Semantics(
        button: true,
        selected: isSelected,
        enabled: enabled,
        label: semanticLabel,
        child: Material(
          color: cardColor,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            onTap: enabled ? () => _selectAnswer(letter) : null,
            borderRadius: BorderRadius.circular(22),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: borderColor,
                  width: revealed && (isSelected || isCorrect) ? 1.6 : 1,
                ),
              ),
              child: Row(
                children: [
                  // ==================================
                  // LABEL A, B, C, D
                  // ==================================

                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 43,
                    height: 43,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: letterBackground,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      letter,
                      style: TextStyle(
                        color: letterColor,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),

                  const SizedBox(width: 14),

                  // ==================================
                  // TEKS JAWABAN
                  // ==================================
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: answerColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                      ),
                    ),
                  ),

                  const SizedBox(width: 8),

                  // ==================================
                  // IKON STATUS JAWABAN
                  // ==================================
                  if (trailingIcon != null)
                    Icon(trailingIcon, color: trailingColor, size: 25)
                  else
                    Icon(
                      Icons.radio_button_unchecked_rounded,
                      color: colors.inactive,
                      size: 23,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // FEEDBACK JAWABAN
  //
  // Menampilkan jawaban benar secara langsung.
  //
  // LiveRegion membantu pembaca layar
  // membaca feedback setelah pengguna memilih.
  // ==========================================

  Widget _buildFeedbackCard() {
    final correct = _isCorrect;

    final color = correct ? colors.success : colors.error;

    final bg = correct ? colors.successBackground : colors.errorBackground;

    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: color.withValues(alpha: 0.20)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 45,
              height: 45,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.13),
                shape: BoxShape.circle,
              ),
              child: Icon(
                correct ? Icons.check_rounded : Icons.close_rounded,
                color: color,
                size: 27,
              ),
            ),

            const SizedBox(width: 13),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    correct ? 'Jawaban benar!' : 'Belum tepat',
                    style: TextStyle(
                      color: color,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),

                  const SizedBox(height: 6),

                  if (!correct)
                    Text(
                      'Jawaban yang benar:',
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),

                  if (!correct) const SizedBox(height: 5),

                  Text(
                    _question.word.trim().isEmpty
                        ? _question.correctAnswer
                        : '${_question.word} = '
                              '${_question.correctAnswer}',
                    style: TextStyle(
                      color: color,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // TOMBOL LANJUT / SELESAI
  // ==========================================

  Widget _buildNextButton() {
    final enabled = _canContinue;

    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: double.infinity,
        height: 57,
        decoration: BoxDecoration(
          gradient: enabled ? colors.primaryGradient : null,
          color: enabled ? null : colors.border,
          borderRadius: BorderRadius.circular(30),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: colors.brandSecondary.withValues(alpha: 0.22),
                    blurRadius: 20,
                    offset: const Offset(0, 9),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: colors.transparent,
          borderRadius: BorderRadius.circular(30),
          child: InkWell(
            onTap: enabled ? _nextQuestion : null,
            borderRadius: BorderRadius.circular(30),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _isLast ? 'Selesai Quiz' : 'Lanjut',
                        style: TextStyle(
                          color: enabled ? colors.white : colors.muted,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(width: 11),

                      Icon(
                        _isLast
                            ? Icons.check_rounded
                            : Icons.arrow_forward_rounded,
                        color: enabled ? colors.white : colors.muted,
                        size: 24,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // EMPTY / INVALID STATE
  // ==========================================

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: colors.selected,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.quiz_outlined, color: colors.primary, size: 43),
            ),

            const SizedBox(height: 23),

            Text(
              'Quiz belum tersedia',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.ink,
                fontSize: 23,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),

            const SizedBox(height: 10),

            Text(
              _sessionError ?? 'Belum ada pertanyaan.',
              textAlign: TextAlign.center,
              style: subtitleStyle,
            ),

            const SizedBox(height: 8),

            Text(
              'Kembali ke Smart Quiz untuk memilih '
              'materi Kamus atau Phrasebook.',
              textAlign: TextAlign.center,
              style: subtitleStyle,
            ),

            const SizedBox(height: 25),

            SizedBox(
              width: double.infinity,
              height: 51,
              child: ElevatedButton(
                onPressed: _interactionLocked ? null : _backToSetup,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(27),
                  ),
                ),
                child: const Text(
                  'Kembali',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // QUIZ CONTENT
  // ==========================================

  Widget _buildQuizContent() {
    return ListView(
      controller: _scrollController,

      physics: const BouncingScrollPhysics(),

      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),

      children: [
        // ==================================
        // HEADER
        // ==================================

        _buildHeader(),

        const SizedBox(height: 24),

        // ==================================
        // PROGRESS
        // ==================================
        _buildProgressCard(),

        const SizedBox(height: 22),

        // ==================================
        // PERTANYAAN
        // ==================================
        _buildQuestionCard(),

        const SizedBox(height: 25),

        Text(
          'Pilih jawaban yang benar',
          style: TextStyle(
            color: colors.ink,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),

        const SizedBox(height: 13),

        // ==================================
        // PILIHAN JAWABAN
        // ==================================
        ..._question.answers.map(_buildAnswerTile),

        // ==================================
        // FEEDBACK
        // ==================================
        if (_hasAnswered) ...[
          const SizedBox(height: 8),

          _buildFeedbackCard(),

          const SizedBox(height: 20),
        ] else ...[
          const SizedBox(height: 10),

          Text(
            'Pilih salah satu jawaban '
            'untuk melanjutkan.',
            textAlign: TextAlign.center,
            style: subtitleStyle,
          ),

          const SizedBox(height: 18),
        ],

        // ==================================
        // TOMBOL BERIKUTNYA
        // ==================================
        _buildNextButton(),

        const SizedBox(height: 8),
      ],
    );
  }

  // ==========================================
  // HALAMAN UTAMA
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final embedded = MainTabShell.isEmbedded(context);

    final invalidSession = _sessionError != null || !_hasQuestions;

    return PopScope(
      canPop: _allowExit || invalidSession,

      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _allowExit || invalidSession || _interactionLocked) {
          return;
        }

        unawaited(_requestExit());
      },

      child: Scaffold(
        backgroundColor: colors.background,

        body: SafeArea(
          child: invalidSession
              ? Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                      child: _buildHeader(),
                    ),

                    Expanded(child: _buildEmptyState()),
                  ],
                )
              : _buildQuizContent(),
        ),

        // ======================================
        // BOTTOM NAVIGATION
        // ======================================
        // Hindari bottom navigation ganda.
        // SafeArea tersedia di bottom_nav.dart.
        // ======================================
        bottomNavigationBar: embedded
            ? null
            : BottomNav(
                currentIndex: 2,
                onChanged: (index) {
                  if (_interactionLocked) return;

                  if (invalidSession) {
                    openTab(context, index);
                  } else {
                    unawaited(_requestExit(targetTab: index));
                  }
                },
              ),
      ),
    );
  }
}
