import 'dart:math';

import 'package:flutter/material.dart';

import '../nav.dart';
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
    return text.trim().toLowerCase().replaceAll(
          RegExp(r'\s+'),
          ' ',
        );
  }

  // Mengambil materi valid.
  // Kata yang memiliki arti berbeda dalam
  // sumber yang sama dilewati agar tidak ambigu.

  static List<QuizMaterial> prepareMaterials(
    List<QuizMaterial> materials,
  ) {
    final grouped = <String, List<QuizMaterial>>{};

    for (final material in materials) {
      final english = material.english.trim();
      final indonesia = material.indonesia.trim();

      if (english.isEmpty || indonesia.isEmpty) {
        continue;
      }

      final key = _normalize(english);

      grouped.putIfAbsent(
        key,
        () => <QuizMaterial>[],
      );

      grouped[key]!.add(
        QuizMaterial(
          id: material.id,
          english: english,
          indonesia: indonesia,
        ),
      );
    }

    final valid = <QuizMaterial>[];

    for (final group in grouped.values) {
      final meanings = group
          .map(
            (material) => _normalize(
              material.indonesia,
            ),
          )
          .toSet();

      // Jangan membuat pertanyaan ambigu.

      if (meanings.length != 1) {
        continue;
      }

      valid.add(group.first);
    }

    return valid;
  }

  static int availableQuestionCount(
    List<QuizMaterial> materials,
  ) {
    final valid = prepareMaterials(materials);

    final uniqueMeanings = valid
        .map(
          (material) => _normalize(
            material.indonesia,
          ),
        )
        .toSet();

    // Dibutuhkan minimal empat arti berbeda
    // untuk satu jawaban benar dan tiga pengecoh.

    if (uniqueMeanings.length < 4) {
      return 0;
    }

    return valid.length;
  }

  static List<QuizQuestion> generate({
    required List<QuizMaterial> materials,
    required QuizSetupSelection selection,
    Random? random,
  }) {
    final rng = random ?? Random();

    if (selection.questionCount <= 0) {
      throw ArgumentError(
        'Jumlah soal harus lebih dari nol.',
      );
    }

    final valid = prepareMaterials(materials);

    if (valid.length < selection.questionCount) {
      throw StateError(
        'Materi soal tidak mencukupi.',
      );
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
      throw StateError(
        'Diperlukan minimal empat arti yang berbeda.',
      );
    }

    final shuffledMaterials = List<QuizMaterial>.of(valid)..shuffle(rng);

    final selectedMaterials =
        shuffledMaterials.take(selection.questionCount).toList();

    final questions = <QuizQuestion>[];

    const letters = ['A', 'B', 'C', 'D'];

    for (final material in selectedMaterials) {
      final correctMeaning = _normalize(
        material.indonesia,
      );

      final distractors = meanings.entries
          .where(
            (entry) => entry.key != correctMeaning,
          )
          .map((entry) => entry.value)
          .toList()
        ..shuffle(rng);

      final options = <String>[
        material.indonesia,
        ...distractors.take(3),
      ]..shuffle(rng);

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
        throw StateError(
          'Jawaban benar tidak ditemukan.',
        );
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
  // TYPOGRAPHY
  // ==========================================

  TextStyle get pageTitleStyle => TextStyle(
        color: colors.ink,
        fontSize: 27,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.9,
      );

  TextStyle get subtitleStyle => TextStyle(
        color: colors.muted,
        fontSize: 13,
        height: 1.4,
      );

  TextStyle get itemTitleStyle => TextStyle(
        color: colors.ink,
        fontSize: 15,
        fontWeight: FontWeight.w800,
      );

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
          answers: List.unmodifiable(
            question.answers,
          ),
        ),
      ),
    );

    _validateSession();
  }

  // ==========================================
  // VALIDASI SESI
  // ==========================================

  void _validateSession() {
    if (_questions.isEmpty) {
      _sessionError = 'Materi soal belum tersedia.';

      return;
    }

    final expectedCount = widget.selection?.questionCount;

    if (expectedCount != null && expectedCount != _questions.length) {
      _sessionError = 'Jumlah soal tidak sesuai '
          'dengan konfigurasi quiz.';

      return;
    }

    for (final question in _questions) {
      if (question.prompt.trim().isEmpty || question.answers.length != 4) {
        _sessionError = 'Format pertanyaan tidak valid.';

        return;
      }

      final letters = question.answers.map((answer) => answer.$1).toSet();

      final uniqueAnswers = question.answers
          .map(
            (answer) => answer.$2.trim().toLowerCase().replaceAll(
                  RegExp(r'\s+'),
                  ' ',
                ),
          )
          .toSet();

      final correctCount = question.answers
          .where(
            (answer) => answer.$1 == question.correct,
          )
          .length;

      final hasEmptyAnswer = question.answers.any(
        (answer) => answer.$1.trim().isEmpty || answer.$2.trim().isEmpty,
      );

      if (letters.length != 4 ||
          uniqueAnswers.length != 4 ||
          correctCount != 1 ||
          hasEmptyAnswer) {
        _sessionError = 'Pilihan jawaban tidak valid.';

        return;
      }
    }
  }

  // ==========================================
  // PILIH JAWABAN
  // ==========================================

  void _selectAnswer(String option) {
    if (_hasAnswered ||
        _finishing ||
        _confirmingExit ||
        _sessionError != null) {
      return;
    }

    final validOption = _question.answers.any(
      (answer) => answer.$1 == option,
    );

    if (!validOption) return;

    setState(() {
      _selected = option;

      _answerHistory.add(
        QuizAnswerRecord(
          question: _question,
          selectedAnswer: option,
        ),
      );
    });
  }

  // ==========================================
  // JAWABAN SALAH AKTUAL
  // ==========================================

  List<String> _getWrongWords() {
    return _answerHistory.where((answer) => !answer.isCorrect).map((answer) {
      final question = answer.question;

      final word =
          question.word.trim().isEmpty ? question.prompt : question.word;

      return '$word = ${question.correctAnswer}';
    }).toList();
  }

  // ==========================================
  // LANJUT KE PERTANYAAN BERIKUTNYA
  // ==========================================

  void _nextQuestion() {
    if (!_hasAnswered || _finishing || _confirmingExit) {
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
  }

  // ==========================================
  // SELESAIKAN QUIZ
  // ==========================================

  void _finishQuiz() {
    if (_finishing || _answeredCount != _total) {
      return;
    }

    final score = _score;
    final total = _total;
    final wrongWords = _getWrongWords();

    setState(() {
      _finishing = true;
      _allowExit = true;
    });

    // Gunakan pushReplacement agar sesi
    // yang selesai tidak dapat dijawab ulang.

    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(
        builder: (_) => S11QuizResult(
          score: score,
          total: total,
          wrongWords: wrongWords,
        ),
      ),
    );
  }

  // ==========================================
  // KONFIRMASI KELUAR QUIZ
  // ==========================================

  Future<void> _requestExit({
    int? targetTab,
  }) async {
    if (_confirmingExit || _finishing) {
      return;
    }

    _confirmingExit = true;

    try {
      final shouldExit = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          final dialogColors = dialogContext.appColors;

          return AlertDialog(
            backgroundColor: dialogColors.surface,
            surfaceTintColor: dialogColors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            contentPadding: const EdgeInsets.fromLTRB(
              24,
              24,
              24,
              10,
            ),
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
    } finally {
      _confirmingExit = false;
    }
  }

  // ==========================================
  // KEMBALI KE SETUP
  // ==========================================

  void _backToSetup() {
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
          shadowColor: colors.muted.withValues(
            alpha: 0.09,
          ),
          child: InkWell(
            onTap: _finishing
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
              Text(
                'Smart Quiz',
                style: pageTitleStyle,
              ),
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
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: colors.selected,
              borderRadius: BorderRadius.circular(19),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.stars_rounded,
                  color: colors.primary,
                  size: 19,
                ),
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
        border: Border.all(
          color: colors.border,
        ),
        boxShadow: _cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Progress Quiz',
                  style: itemTitleStyle,
                ),
              ),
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
              tween: Tween<double>(
                begin: 0,
                end: _progress,
              ),
              duration: const Duration(
                milliseconds: 350,
              ),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) {
                final progressColors = context.appColors;

                return LinearProgressIndicator(
                  value: value,
                  minHeight: 9,
                  backgroundColor: progressColors.selected,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    progressColors.primary,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              // ==================================
              // JUMLAH JAWABAN BENAR
              // ==================================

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

              const SizedBox(width: 17),

              // ==================================
              // JUMLAH JAWABAN SALAH
              // ==================================

              Icon(
                Icons.cancel_rounded,
                color: colors.error,
                size: 17,
              ),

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
    );
  }

  // ==========================================
  // KARTU PERTANYAAN
  // ==========================================

  Widget _buildQuestionCard() {
    final displayWord =
        _question.word.trim().isEmpty ? _question.prompt : _question.word;

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: colors.primaryGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: colors.brandSecondary.withValues(
              alpha: 0.20,
            ),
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
                color: colors.white.withValues(
                  alpha: 0.08,
                ),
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
                color: colors.white.withValues(
                  alpha: 0.05,
                ),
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
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: colors.white.withValues(
                          alpha: 0.18,
                        ),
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
                      color: colors.white.withValues(
                        alpha: 0.88,
                      ),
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
                    color: colors.white.withValues(
                      alpha: 0.82,
                    ),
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

  Widget _buildAnswerTile(
    (String, String) answer,
  ) {
    final (letter, label) = answer;

    final revealed = _hasAnswered;

    final isCorrect = letter == _question.correct;

    final isSelected = letter == _selected;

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
    }

    return Padding(
      padding: const EdgeInsets.only(
        bottom: 11,
      ),
      child: Semantics(
        button: true,
        selected: isSelected,
        enabled: !revealed && !_finishing,
        label: 'Pilihan $letter, $label',
        child: Material(
          color: cardColor,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            onTap: revealed || _finishing ? null : () => _selectAnswer(letter),
            borderRadius: BorderRadius.circular(22),
            child: AnimatedContainer(
              duration: const Duration(
                milliseconds: 180,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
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
                    duration: const Duration(
                      milliseconds: 180,
                    ),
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
                    Icon(
                      trailingIcon,
                      color: trailingColor,
                      size: 25,
                    )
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
  // ==========================================

  Widget _buildFeedbackCard() {
    final correct = _isCorrect;

    final color = correct ? colors.success : colors.error;

    final bg = correct ? colors.successBackground : colors.errorBackground;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: color.withValues(
            alpha: 0.20,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 45,
            height: 45,
            decoration: BoxDecoration(
              color: color.withValues(
                alpha: 0.13,
              ),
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
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 12,
                    ),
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
    );
  }

  // ==========================================
  // TOMBOL LANJUT / SELESAI
  // ==========================================

  Widget _buildNextButton() {
    final enabled = _hasAnswered && !_finishing;

    return AnimatedContainer(
      duration: const Duration(
        milliseconds: 180,
      ),
      width: double.infinity,
      height: 57,
      decoration: BoxDecoration(
        gradient: enabled ? colors.primaryGradient : null,
        color: enabled ? null : colors.border,
        borderRadius: BorderRadius.circular(30),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: colors.brandSecondary.withValues(
                    alpha: 0.22,
                  ),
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
                  _isLast ? Icons.check_rounded : Icons.arrow_forward_rounded,
                  color: enabled ? colors.white : colors.muted,
                  size: 24,
                ),
              ],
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
              child: Icon(
                Icons.quiz_outlined,
                color: colors.primary,
                size: 43,
              ),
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
                onPressed: _backToSetup,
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
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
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
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        20,
        18,
        20,
        28,
      ),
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

        ..._question.answers.map(
          _buildAnswerTile,
        ),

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
        if (didPop || _allowExit || invalidSession) {
          return;
        }

        _requestExit();
      },
      child: Scaffold(
        backgroundColor: colors.background,

        body: SafeArea(
          child: invalidSession
              ? Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        20,
                        18,
                        20,
                        0,
                      ),
                      child: _buildHeader(),
                    ),
                    Expanded(
                      child: _buildEmptyState(),
                    ),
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
                  if (_finishing) return;

                  if (invalidSession) {
                    openTab(context, index);
                  } else {
                    _requestExit(
                      targetTab: index,
                    );
                  }
                },
              ),
      ),
    );
  }
}
