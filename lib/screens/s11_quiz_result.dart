import 'package:flutter/material.dart';

import '../nav.dart';
import '../theme/theme_extensions.dart';
import '../widgets/bottom_nav.dart';

// ==============================================
// LASTSEEN - SMART QUIZ RESULT
// ==============================================
// 1. Menampilkan hasil quiz yang sebenarnya.
// 2. Menampilkan persentase nilai.
// 3. Menampilkan jumlah benar dan salah.
// 4. Menampilkan materi yang perlu ditinjau.
// 5. Rekomendasi berdasarkan hasil quiz.
// 6. Tidak menggunakan data dummy.
// 7. Font mengikuti tema global LastSeen.
// 8. Mendukung Light Mode dan Dark Mode.
//
// UPDATE:
// - Mendukung informasi sumber Quiz.
// - Mendukung topik Phrasebook.
// - Mendukung waktu penyelesaian Quiz.
// - Mendukung detail jawaban pengguna.
// - Review materi yang salah secara langsung.
// - Pencegahan navigasi ganda.
// - Mendukung layar kecil.
// - Kompatibel dengan S10 sebelumnya.
//
// Penyimpanan riwayat permanen dilakukan
// melalui service terpisah.
//
// Tidak menyimpan hasil berulang kali
// ketika halaman dibangun ulang.
// ==============================================

// ==============================================
// MODEL DETAIL JAWABAN QUIZ
//
// Digunakan untuk menerima detail jawaban
// dari halaman Quiz Player.
//
// Tidak membuat data jawaban dummy.
// ==============================================

@immutable
class QuizResultAnswer {
  final String word;

  final String selectedAnswer;

  final String correctAnswer;

  final bool isCorrect;

  const QuizResultAnswer({
    required this.word,
    required this.selectedAnswer,
    required this.correctAnswer,
    required this.isCorrect,
  });
}

// ==============================================
// MODEL INFORMASI SESI QUIZ
//
// Metadata bersifat opsional agar kompatibel
// dengan halaman S10 versi sebelumnya.
// ==============================================

@immutable
class QuizResultSession {
  final String id;

  final String source;

  final String? topicId;

  final String? topicName;

  final DateTime completedAt;

  const QuizResultSession({
    required this.id,
    required this.source,
    required this.completedAt,
    this.topicId,
    this.topicName,
  });

  String get sourceLabel {
    final normalized = source.trim().toLowerCase();

    if (normalized == 'dictionary' || normalized == 'kamus') {
      return 'Kamus';
    }

    if (normalized == 'phrasebook') {
      final topic = topicName?.trim();

      if (topic != null && topic.isNotEmpty) {
        return 'Phrasebook · $topic';
      }

      return 'Phrasebook';
    }

    final value = source.trim();

    return value.isEmpty ? 'Sumber belum tersedia' : value;
  }
}

// ==============================================
// MODEL MATERI REVIEW INTERNAL
// ==============================================

@immutable
class _QuizReviewItem {
  final String word;

  final String meaning;

  final String? selectedAnswer;

  const _QuizReviewItem({
    required this.word,
    required this.meaning,
    this.selectedAnswer,
  });
}

// ==============================================
// HALAMAN QUIZ RESULT
// ==============================================

class S11QuizResult extends StatefulWidget {
  final int score;

  final int total;

  final List<String> wrongWords;

  // ==========================================
  // DATA TAMBAHAN OPSIONAL
  //
  // Tidak wajib dikirim oleh S10 lama.
  // ==========================================

  final QuizResultSession? session;

  final List<QuizResultAnswer> answerDetails;

  const S11QuizResult({
    super.key,
    required this.score,
    required this.total,
    required this.wrongWords,
    this.session,
    this.answerDetails = const [],
  });

  @override
  State<S11QuizResult> createState() => _S11QuizResultState();
}

class _S11QuizResultState extends State<S11QuizResult> {
  // ==========================================
  // SISTEM TEMA TERPUSAT
  // ==========================================

  AppThemeColors get colors => context.appColors;

  // ==========================================
  // DATA HASIL QUIZ
  // ==========================================

  int get score => widget.score;

  int get total => widget.total;

  late final List<String> _wrongWords;

  late final List<QuizResultAnswer> _answerDetails;

  // ==========================================
  // STATE
  // ==========================================

  bool _navigationBusy = false;

  bool _reviewOpen = false;

  // ==========================================
  // LIFECYCLE
  // ==========================================

  @override
  void initState() {
    super.initState();

    // Salin data sesi agar tidak berubah
    // akibat perubahan list dari halaman asal.

    _wrongWords = List<String>.unmodifiable(widget.wrongWords);

    _answerDetails = List<QuizResultAnswer>.unmodifiable(widget.answerDetails);
  }

  // ==========================================
  // TYPOGRAPHY
  // Mengikuti sistem tema terpusat.
  // ==========================================

  TextStyle _pageTitleStyle(AppThemeColors colors) {
    return TextStyle(
      color: colors.ink,
      fontSize: 27,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.9,
    );
  }

  TextStyle _subtitleStyle(AppThemeColors colors) {
    return TextStyle(color: colors.muted, fontSize: 13, height: 1.4);
  }

  TextStyle _sectionTitleStyle(AppThemeColors colors) {
    return TextStyle(
      color: colors.ink,
      fontSize: 18,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.3,
    );
  }

  TextStyle _itemTitleStyle(AppThemeColors colors) {
    return TextStyle(
      color: colors.ink,
      fontSize: 15,
      fontWeight: FontWeight.w800,
    );
  }

  // ==========================================
  // VALIDASI HASIL QUIZ
  // ==========================================

  bool get _validResult => total > 0 && score >= 0 && score <= total;

  int get _correctCount => _validResult ? score : 0;

  int get _wrongCount => _validResult ? total - score : 0;

  double get _progress {
    if (!_validResult) {
      return 0.0;
    }

    return (score / total).clamp(0.0, 1.0).toDouble();
  }

  int get _percentage => (_progress * 100).round();

  // ==========================================
  // NORMALISASI TEKS
  // ==========================================

  String _normalize(String text) {
    return text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  // ==========================================
  // VALIDASI DETAIL JAWABAN
  //
  // Jika detail lengkap tersedia, jumlah
  // jawaban harus sesuai dengan total soal.
  //
  // Jumlah jawaban benar juga harus
  // sesuai dengan skor aktual.
  //
  // Jika tidak valid, gunakan wrongWords
  // yang dikirim oleh S10 sebelumnya.
  // ==========================================

  bool get _hasValidAnswerDetails {
    if (!_validResult ||
        _answerDetails.isEmpty ||
        _answerDetails.length != total) {
      return false;
    }

    final correctCount = _answerDetails
        .where((answer) => answer.isCorrect)
        .length;

    if (correctCount != score) {
      return false;
    }

    for (final answer in _answerDetails) {
      if (answer.word.trim().isEmpty ||
          answer.selectedAnswer.trim().isEmpty ||
          answer.correctAnswer.trim().isEmpty) {
        return false;
      }

      final sameAnswer =
          _normalize(answer.selectedAnswer) == _normalize(answer.correctAnswer);

      if (sameAnswer != answer.isCorrect) {
        return false;
      }
    }

    return true;
  }

  // ==========================================
  // MATERI YANG PERLU DITINJAU
  //
  // Prioritas:
  // 1. Detail jawaban asli dari S10.
  // 2. Format wrongWords sebelumnya.
  //
  // Tidak membuat jawaban pengguna
  // apabila datanya belum dikirim.
  // ==========================================

  List<_QuizReviewItem> get _reviewItems {
    if (!_validResult || _wrongCount == 0) {
      return const [];
    }

    final items = <_QuizReviewItem>[];

    final seen = <String>{};

    // ========================================
    // DETAIL JAWABAN LENGKAP
    // ========================================

    if (_hasValidAnswerDetails) {
      for (final answer in _answerDetails) {
        if (answer.isCorrect) {
          continue;
        }

        final word = answer.word.trim();

        final meaning = answer.correctAnswer.trim();

        final selected = answer.selectedAnswer.trim();

        final key =
            '${_normalize(word)}'
            '\u0000${_normalize(meaning)}'
            '\u0000${_normalize(selected)}';

        if (!seen.add(key)) {
          continue;
        }

        items.add(
          _QuizReviewItem(
            word: word,
            meaning: meaning,
            selectedAnswer: selected,
          ),
        );
      }

      return List.unmodifiable(items);
    }

    // ========================================
    // KOMPATIBILITAS S10 SEBELUMNYA
    //
    // Format:
    // Kata Inggris = arti Indonesia
    // ========================================

    for (final item in _wrongWords) {
      final value = item.trim();

      if (value.isEmpty) {
        continue;
      }

      final separator = value.indexOf(' = ');

      final String word;

      final String meaning;

      if (separator >= 0) {
        word = value.substring(0, separator).trim();

        meaning = value.substring(separator + 3).trim();
      } else {
        word = value;

        meaning = '';
      }

      if (word.isEmpty) {
        continue;
      }

      final key =
          '${_normalize(word)}'
          '\u0000${_normalize(meaning)}';

      if (!seen.add(key)) {
        continue;
      }

      items.add(_QuizReviewItem(word: word, meaning: meaning));

      if (items.length >= _wrongCount) {
        break;
      }
    }

    return List.unmodifiable(items);
  }

  // ==========================================
  // PESAN HASIL QUIZ
  // ==========================================

  String get _resultTitle {
    if (!_validResult) {
      return 'Hasil belum tersedia';
    }

    if (_correctCount == total) {
      return 'Luar biasa!';
    }

    if (_percentage >= 80) {
      return 'Kerja bagus!';
    }

    if (_percentage >= 60) {
      return 'Terus tingkatkan!';
    }

    return 'Tetap semangat!';
  }

  // ==========================================
  // REKOMENDASI BELAJAR
  // ==========================================

  String get _recommendation {
    if (!_validResult) {
      return 'Mulai sesi quiz baru untuk '
          'mendapatkan hasil latihan.';
    }

    if (_wrongCount == 0) {
      return 'Semua jawabanmu benar. '
          'Coba materi atau topik lain '
          'untuk memperluas pemahamanmu.';
    }

    if (_percentage >= 80) {
      return 'Hasil latihanmu sudah baik. '
          'Pelajari kembali materi yang '
          'masih belum tepat.';
    }

    if (_percentage >= 60) {
      return 'Ulangi materi yang belum dikuasai '
          'sebelum memulai quiz berikutnya.';
    }

    return 'Luangkan waktu untuk mempelajari '
        'kembali materi Kamus dan Phrasebook, '
        'kemudian coba quiz lagi.';
  }

  // ==========================================
  // FORMAT WAKTU SESI
  //
  // Menggunakan waktu asli yang dikirim S10.
  //
  // Tidak membuat waktu penyelesaian baru
  // ketika halaman hasil dibuka.
  // ==========================================

  String _formatCompletedAt(DateTime date) {
    final local = date.toLocal();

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

    final hour = local.hour.toString().padLeft(2, '0');

    final minute = local.minute.toString().padLeft(2, '0');

    return '$day $month ${local.year}'
        ' · $hour:$minute';
  }

  // ==========================================
  // SHADOW
  // ==========================================

  List<BoxShadow> _cardShadow(AppThemeColors colors) {
    return [
      BoxShadow(
        color: colors.muted.withValues(alpha: 0.10),
        blurRadius: 20,
        offset: const Offset(0, 7),
      ),
    ];
  }

  // ==========================================
  // PESAN
  // ==========================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ==========================================
  // VALIDASI NAVIGASI
  // ==========================================

  bool get _canInteract {
    return mounted &&
        !_navigationBusy &&
        !_reviewOpen &&
        (ModalRoute.of(context)?.isCurrent ?? true);
  }

  // ==========================================
  // NAVIGASI
  //
  // Mencegah perpindahan halaman berulang
  // ketika pengguna menekan tombol cepat.
  // ==========================================

  Future<void> _navigateToTab(int index) async {
    if (!_canInteract) return;

    if (index < 0 || index > 4) {
      return;
    }

    setState(() {
      _navigationBusy = true;
    });

    try {
      openTab(context, index);

      await WidgetsBinding.instance.endOfFrame;
    } catch (error) {
      debugPrint('Gagal membuka halaman: $error');

      _showMessage('Halaman belum dapat dibuka.');
    } finally {
      if (mounted) {
        setState(() {
          _navigationBusy = false;
        });
      }
    }
  }

  void _backToLearn() {
    _navigateToTab(2);
  }

  void _openLibrary() {
    _navigateToTab(3);
  }

  // ==========================================
  // HEADER QUIZ RESULT
  // ==========================================

  Widget _buildHeader(BuildContext context) {
    final colors = context.appColors;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          elevation: 2,
          shadowColor: colors.muted.withValues(alpha: 0.09),
          child: InkWell(
            onTap: _navigationBusy || _reviewOpen ? null : _backToLearn,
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
              Text('Quiz Result', style: _pageTitleStyle(colors)),

              const SizedBox(height: 4),

              Text(
                'Lihat hasil dan evaluasi latihanmu',
                style: _subtitleStyle(colors),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // CIRCULAR PROGRESS
  //
  // Animasi asli tetap dipertahankan.
  // ==========================================

  Widget _buildCircularScore(AppThemeColors colors) {
    return Semantics(
      label: 'Skor akhir $_percentage persen',
      child: ExcludeSemantics(
        child: SizedBox(
          width: 142,
          height: 142,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.0, end: _progress),
            duration: const Duration(milliseconds: 850),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: value,
                      strokeWidth: 10,
                      strokeCap: StrokeCap.round,
                      backgroundColor: colors.white.withValues(alpha: 0.20),
                      valueColor: AlwaysStoppedAnimation<Color>(colors.white),
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${(value * 100).round()}%',
                            style: TextStyle(
                              color: colors.white,
                              fontSize: 40,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1.7,
                            ),
                          ),
                        ),

                        const SizedBox(height: 2),

                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Skor akhir',
                            style: TextStyle(
                              color: colors.white.withValues(alpha: 0.88),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ==========================================
  // HERO CARD
  //
  // Gradient, dekorasi, ukuran, dan
  // animasi utama mengikuti desain asli.
  // ==========================================

  Widget _buildResultCard(AppThemeColors colors) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: colors.primaryGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: colors.brandSecondary.withValues(alpha: 0.25),
            blurRadius: 27,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          // ==================================
          // DEKORASI LINGKARAN KANAN ATAS
          // ==================================

          Positioned(
            top: -75,
            right: -65,
            child: Container(
              width: 230,
              height: 230,
              decoration: BoxDecoration(
                color: colors.white.withValues(alpha: 0.07),
                shape: BoxShape.circle,
              ),
            ),
          ),

          // ==================================
          // DEKORASI LINGKARAN KIRI BAWAH
          // ==================================
          Positioned(
            bottom: -100,
            left: -70,
            child: Container(
              width: 230,
              height: 230,
              decoration: BoxDecoration(
                color: colors.white.withValues(alpha: 0.06),
                shape: BoxShape.circle,
              ),
            ),
          ),

          // ==================================
          // DEKORASI SPARKLE
          // ==================================
          Positioned(
            top: 75,
            left: 27,
            child: Icon(
              Icons.auto_awesome_rounded,
              color: colors.white.withValues(alpha: 0.65),
              size: 24,
            ),
          ),

          Positioned(
            top: 160,
            right: 25,
            child: Icon(
              Icons.auto_awesome_rounded,
              color: colors.white.withValues(alpha: 0.50),
              size: 20,
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(22, 23, 22, 25),
            child: Column(
              children: [
                // ==================================
                // LABEL LATIHAN SELESAI
                // ==================================

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Text(
                    'LATIHAN SELESAI',
                    style: TextStyle(
                      color: colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                // ==================================
                // ANIMASI SKOR AKHIR
                // ==================================
                _buildCircularScore(colors),

                const SizedBox(height: 22),

                // ==================================
                // PESAN HASIL QUIZ
                // ==================================
                Text(
                  _resultTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  'Kamu menjawab $_correctCount dari '
                  '$total soal dengan benar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.white.withValues(alpha: 0.88),
                    fontSize: 13,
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
  // INFORMASI SESI QUIZ
  //
  // Hanya ditampilkan apabila S10
  // mengirim metadata sesi.
  //
  // Tidak menampilkan sumber atau
  // waktu palsu.
  // ==========================================

  Widget _buildSessionInformation(AppThemeColors colors) {
    final session = widget.session;

    if (session == null) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: colors.border),
        boxShadow: _cardShadow(colors),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ==================================
          // SUMBER QUIZ
          // ==================================

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.menu_book_rounded, color: colors.primary, size: 20),

              const SizedBox(width: 10),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Sumber Quiz', style: _subtitleStyle(colors)),

                    const SizedBox(height: 4),

                    Text(session.sourceLabel, style: _itemTitleStyle(colors)),
                  ],
                ),
              ),
            ],
          ),

          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Divider(color: colors.border, height: 1),
          ),

          // ==================================
          // WAKTU PENYELESAIAN
          // ==================================
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.schedule_rounded, color: colors.primary, size: 20),

              const SizedBox(width: 10),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Waktu selesai', style: _subtitleStyle(colors)),

                    const SizedBox(height: 4),

                    Text(
                      _formatCompletedAt(session.completedAt),
                      style: _itemTitleStyle(colors),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // CARD STATISTIK
  // ==========================================

  Widget _buildStatCard({
    required AppThemeColors colors,
    required IconData icon,
    required String value,
    required String label,
    required Color color,
    required Color iconBackground,
  }) {
    return Expanded(
      child: Semantics(
        label: '$label: $value',
        child: ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: colors.border),
              boxShadow: _cardShadow(colors),
            ),
            child: Column(
              children: [
                Container(
                  width: 39,
                  height: 39,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, size: 23, color: color),
                ),

                const SizedBox(height: 11),

                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: TextStyle(
                      color: color,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                ),

                const SizedBox(height: 4),

                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // STATISTIK HASIL QUIZ
  // ==========================================

  Widget _buildStatistics(AppThemeColors colors) {
    return Row(
      children: [
        // ==================================
        // TOTAL SOAL
        // ==================================

        _buildStatCard(
          colors: colors,
          icon: Icons.format_list_bulleted_rounded,
          value: '$total',
          label: 'Total soal',
          color: colors.primary,
          iconBackground: colors.selected,
        ),

        const SizedBox(width: 10),

        // ==================================
        // JAWABAN BENAR
        // ==================================
        _buildStatCard(
          colors: colors,
          icon: Icons.check_circle_rounded,
          value: '$_correctCount',
          label: 'Benar',
          color: colors.success,
          iconBackground: colors.successBackground,
        ),

        const SizedBox(width: 10),

        // ==================================
        // JAWABAN SALAH
        // ==================================
        _buildStatCard(
          colors: colors,
          icon: Icons.cancel_rounded,
          value: '$_wrongCount',
          label: 'Salah',
          color: colors.error,
          iconBackground: colors.errorBackground,
        ),
      ],
    );
  }

  // ==========================================
  // ITEM MATERI YANG SALAH
  //
  // Jika tersedia:
  // - Kata atau frasa Inggris.
  // - Jawaban yang dipilih pengguna.
  // - Jawaban yang benar.
  //
  // Jika detail belum tersedia:
  // - Kata Inggris.
  // - Arti Indonesia.
  // ==========================================

  Widget _buildReviewItem(AppThemeColors colors, _QuizReviewItem item) {
    final selectedAnswer = item.selectedAnswer?.trim();

    final hasSelectedAnswer =
        selectedAnswer != null && selectedAnswer.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: colors.errorBackground,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.cancel_outlined, color: colors.error, size: 25),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ==================================
                // KATA / FRASA
                // ==================================

                Text(item.word, style: _itemTitleStyle(colors)),

                // ==================================
                // JAWABAN PENGGUNA
                //
                // Tidak ditampilkan jika S10
                // belum mengirim detail jawaban.
                // ==================================
                if (hasSelectedAnswer) ...[
                  const SizedBox(height: 6),

                  Text(
                    'Jawabanmu: $selectedAnswer',
                    style: TextStyle(
                      color: colors.error,
                      fontSize: 12,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],

                // ==================================
                // JAWABAN YANG BENAR
                // ==================================
                if (item.meaning.isNotEmpty) ...[
                  const SizedBox(height: 5),

                  Text(
                    hasSelectedAnswer
                        ? 'Jawaban benar: '
                              '${item.meaning}'
                        : item.meaning,
                    style: hasSelectedAnswer
                        ? TextStyle(
                            color: colors.success,
                            fontSize: 13,
                            height: 1.5,
                            fontWeight: FontWeight.w600,
                          )
                        : _subtitleStyle(colors),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // DAFTAR MATERI REVIEW
  // ==========================================

  Widget _buildReviewList(AppThemeColors colors, List<_QuizReviewItem> items) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: colors.border),
        boxShadow: _cardShadow(colors),
      ),
      child: items.isEmpty
          // ==================================
          // DETAIL MATERI BELUM TERSEDIA
          // ==================================
          ? Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                'Detail materi yang salah '
                'belum tersedia.',
                style: _subtitleStyle(colors),
              ),
            )
          // ==================================
          // DAFTAR MATERI YANG SALAH
          // ==================================
          : Column(
              children: [
                for (int i = 0; i < items.length; i++) ...[
                  _buildReviewItem(colors, items[i]),

                  if (i < items.length - 1)
                    Padding(
                      padding: const EdgeInsets.only(left: 74, right: 15),
                      child: Divider(color: colors.border, height: 1),
                    ),
                ],
              ],
            ),
    );
  }

  // ==========================================
  // BAGIAN MATERI YANG PERLU DITINJAU
  // ==========================================

  Widget _buildReviewSection(AppThemeColors colors) {
    final items = _reviewItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Perlu ditinjau', style: _sectionTitleStyle(colors)),
            ),

            Text(
              '${items.length} materi',
              style: TextStyle(
                color: colors.error,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),

        const SizedBox(height: 13),

        _buildReviewList(colors, items),

        // ====================================
        // INFORMASI DETAIL TIDAK LENGKAP
        //
        // Jumlah materi unik bisa berbeda
        // dengan jumlah jawaban salah.
        // ====================================
        if (items.isNotEmpty && items.length < _wrongCount) ...[
          const SizedBox(height: 9),

          Text(
            '$_wrongCount jawaban salah · '
            '${items.length} materi ditampilkan.',
            style: _subtitleStyle(colors),
          ),
        ],
      ],
    );
  }

  // ==========================================
  // REVIEW KOSAKATA
  //
  // Membuka materi salah dari sesi
  // Quiz yang baru diselesaikan.
  //
  // Tidak otomatis menyimpan materi
  // ke Library.
  //
  // Tidak otomatis mengubah status
  // kosakata atau streak belajar.
  // ==========================================

  Future<void> _openReviewSheet() async {
    if (!_canInteract || !_validResult || _wrongCount == 0) {
      return;
    }

    final items = _reviewItems;

    if (items.isEmpty) {
      _showMessage(
        'Detail materi yang salah '
        'belum tersedia.',
      );

      return;
    }

    setState(() {
      _reviewOpen = true;
    });

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: colors.transparent,
        builder: (sheetContext) {
          final sheetColors = sheetContext.appColors;

          return SafeArea(
            top: false,
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
              ),
              decoration: BoxDecoration(
                color: sheetColors.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(30),
                ),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ==================================
                    // HANDLE BOTTOM SHEET
                    // ==================================

                    Center(
                      child: Container(
                        width: 42,
                        height: 5,
                        decoration: BoxDecoration(
                          color: sheetColors.border,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    // ==================================
                    // HEADER REVIEW
                    // ==================================
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: sheetColors.errorBackground,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(
                            Icons.refresh_rounded,
                            color: sheetColors.error,
                            size: 27,
                          ),
                        ),

                        const SizedBox(width: 13),

                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Review Kosakata',
                                style: TextStyle(
                                  color: sheetColors.ink,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),

                              const SizedBox(height: 4),

                              Text(
                                '${items.length} materi '
                                'dari sesi Quiz ini',
                                style: _subtitleStyle(sheetColors),
                              ),
                            ],
                          ),
                        ),

                        IconButton(
                          tooltip: 'Tutup',
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                          },
                          icon: Icon(
                            Icons.close_rounded,
                            color: sheetColors.muted,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    Text(
                      'Pelajari kembali kata dan frasa '
                      'yang belum kamu jawab dengan benar.',
                      style: _subtitleStyle(sheetColors),
                    ),

                    const SizedBox(height: 18),

                    // ==================================
                    // MATERI SALAH AKTUAL
                    // ==================================
                    _buildReviewList(sheetColors, items),

                    const SizedBox(height: 23),

                    // ==================================
                    // TOMBOL SELESAI MENINJAU
                    // ==================================
                    _buildPrimaryButton(
                      colors: sheetColors,
                      label: 'Selesai Review',
                      icon: Icons.check_rounded,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                      },
                    ),

                    const SizedBox(height: 12),

                    // ==================================
                    // BUKA LIBRARY
                    // ==================================
                    SizedBox(
                      width: double.infinity,
                      height: 51,
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: sheetColors.primary,
                          backgroundColor: sheetColors.surface,
                          side: BorderSide(color: sheetColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(27),
                          ),
                        ),
                        child: const Text(
                          'Kembali ke Hasil Quiz',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } catch (error) {
      debugPrint('Gagal membuka review Quiz: $error');

      _showMessage('Review materi belum dapat dibuka.');
    } finally {
      if (mounted) {
        setState(() {
          _reviewOpen = false;
        });
      }
    }
  }

  // ==========================================
  // SEMUA JAWABAN BENAR
  // ==========================================

  Widget _buildPerfectScoreCard(AppThemeColors colors) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.successBackground,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.success.withValues(alpha: 0.20)),
      ),
      child: Row(
        children: [
          Container(
            width: 49,
            height: 49,
            decoration: BoxDecoration(
              color: colors.success.withValues(alpha: 0.13),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.emoji_events_rounded,
              color: colors.success,
              size: 29,
            ),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Semua jawaban benar!',
                  style: TextStyle(
                    color: colors.success,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  'Tidak ada jawaban yang salah '
                  'pada sesi quiz ini.',
                  style: TextStyle(
                    color: colors.success,
                    fontSize: 13,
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
  // REKOMENDASI BELAJAR
  // ==========================================

  Widget _buildRecommendationCard(AppThemeColors colors) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.border),
        boxShadow: _cardShadow(colors),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: colors.selected,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              Icons.lightbulb_outline_rounded,
              color: colors.primary,
              size: 27,
            ),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Rekomendasi belajar', style: _itemTitleStyle(colors)),

                const SizedBox(height: 6),

                Text(
                  _recommendation,
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 13,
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
  // TOMBOL UTAMA
  //
  // Mendukung status aktif dan nonaktif.
  // FittedBox mencegah overflow teks.
  // ==========================================

  Widget _buildPrimaryButton({
    required AppThemeColors colors,
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
  }) {
    final enabled = onTap != null;

    return Semantics(
      button: true,
      enabled: enabled,
      child: Container(
        width: double.infinity,
        height: 57,
        decoration: BoxDecoration(
          color: enabled ? null : colors.disabled,

          gradient: enabled ? colors.primaryGradient : null,

          borderRadius: BorderRadius.circular(30),

          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: colors.brandSecondary.withValues(alpha: 0.25),
                    blurRadius: 23,
                    offset: const Offset(0, 10),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: colors.transparent,
          borderRadius: BorderRadius.circular(30),
          child: InkWell(
            onTap: onTap,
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
                        label,
                        style: TextStyle(
                          color: colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(width: 12),

                      Icon(icon, color: colors.white, size: 24),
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
  // TOMBOL KEMBALI KE LEARN
  // ==========================================

  Widget _buildBackButton(BuildContext context) {
    final colors = context.appColors;

    return SizedBox(
      width: double.infinity,
      height: 54,
      child: OutlinedButton(
        onPressed: _navigationBusy || _reviewOpen ? null : _backToLearn,

        style: OutlinedButton.styleFrom(
          foregroundColor: colors.primary,
          backgroundColor: colors.surface,
          side: BorderSide(color: colors.border, width: 1.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
        ),

        child: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Kembali ke Learn',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // HASIL TIDAK VALID
  //
  // Jangan menampilkan skor atau
  // statistik yang tidak valid.
  // ==========================================

  Widget _buildInvalidResult(BuildContext context) {
    final colors = context.appColors;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(20),
      children: [
        _buildHeader(context),

        const SizedBox(height: 70),

        Center(
          child: Container(
            width: 95,
            height: 95,
            decoration: BoxDecoration(
              color: colors.selected,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.assignment_outlined,
              color: colors.primary,
              size: 44,
            ),
          ),
        ),

        const SizedBox(height: 22),

        Text(
          'Hasil belum tersedia',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: colors.ink,
            fontSize: 23,
            fontWeight: FontWeight.w800,
          ),
        ),

        const SizedBox(height: 10),

        Text(
          'Data hasil quiz tidak valid atau '
          'sesi latihan belum selesai.',
          textAlign: TextAlign.center,
          style: _subtitleStyle(colors),
        ),

        const SizedBox(height: 28),

        _buildPrimaryButton(
          colors: colors,
          label: 'Kembali ke Learn',
          icon: Icons.arrow_forward_rounded,
          onTap: _navigationBusy ? null : _backToLearn,
        ),
      ],
    );
  }

  // ==========================================
  // AKSI UTAMA HASIL QUIZ
  //
  // Jika terdapat materi salah:
  // buka Review Kosakata.
  //
  // Jika semua jawaban benar:
  // buka Library.
  //
  // Jika jawaban salah ada tetapi detail
  // belum tersedia:
  // tetap izinkan membuka Library.
  // ==========================================

  Widget _buildMainAction(AppThemeColors colors) {
    final hasReview = _wrongCount > 0 && _reviewItems.isNotEmpty;

    final locked = _navigationBusy || _reviewOpen;

    return _buildPrimaryButton(
      colors: colors,

      label: hasReview ? 'Review Kosakata' : 'Buka Library',

      icon: Icons.arrow_forward_rounded,

      onTap: locked
          ? null
          : hasReview
          ? _openReviewSheet
          : _openLibrary,
    );
  }

  // ==========================================
  // KONTEN HASIL QUIZ
  // ==========================================

  Widget _buildResultContent(BuildContext context) {
    final colors = context.appColors;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
      children: [
        // ==================================
        // HEADER
        // ==================================

        _buildHeader(context),

        const SizedBox(height: 24),

        // ==================================
        // SKOR AKHIR
        // ==================================
        _buildResultCard(colors),

        const SizedBox(height: 22),

        // ==================================
        // STATISTIK
        // ==================================
        _buildStatistics(colors),

        const SizedBox(height: 25),

        // ==================================
        // INFORMASI SESI
        //
        // Hanya tampil jika metadata
        // asli telah dikirim S10.
        // ==================================
        if (widget.session != null) ...[
          _buildSessionInformation(colors),

          const SizedBox(height: 22),
        ],

        // ==================================
        // MATERI YANG SALAH
        // ==================================
        if (_wrongCount > 0)
          _buildReviewSection(colors)
        else
          _buildPerfectScoreCard(colors),

        const SizedBox(height: 22),

        // ==================================
        // REKOMENDASI BELAJAR
        // ==================================
        _buildRecommendationCard(colors),

        const SizedBox(height: 26),

        // ==================================
        // TOMBOL UTAMA
        // ==================================
        _buildMainAction(colors),

        const SizedBox(height: 13),

        // ==================================
        // KEMBALI KE LEARN
        // ==================================
        _buildBackButton(context),

        const SizedBox(height: 8),
      ],
    );
  }

  // ==========================================
  // HALAMAN UTAMA
  // ==========================================

  @override
  Widget build(BuildContext context) {
    // ======================================
    // SISTEM TEMA TERPUSAT
    // ======================================

    final colors = context.appColors;

    final embedded = MainTabShell.isEmbedded(context);

    return PopScope<void>(
      canPop: !_navigationBusy && !_reviewOpen,

      child: Scaffold(
        backgroundColor: colors.background,

        body: SafeArea(
          child: _validResult
              ? _buildResultContent(context)
              : _buildInvalidResult(context),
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
                  if (_navigationBusy || _reviewOpen) {
                    return;
                  }

                  _navigateToTab(index);
                },
              ),
      ),
    );
  }
}
