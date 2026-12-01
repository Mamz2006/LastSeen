import 'package:flutter/material.dart';

import '../nav.dart';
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
// ==============================================

class S11QuizResult extends StatelessWidget {
  final int score;
  final int total;
  final List<String> wrongWords;

  const S11QuizResult({
    super.key,
    required this.score,
    required this.total,
    required this.wrongWords,
  });

  // ==========================================
  // DESIGN SYSTEM LASTSEEN
  // ==========================================

  static const Color primary = Color(0xFF4664F2);
  static const Color purple = Color(0xFF704CF7);
  static const Color ink = Color(0xFF171C31);
  static const Color muted = Color(0xFF8791AC);
  static const Color background = Color(0xFFF5F7FD);
  static const Color border = Color(0xFFE3E8F5);
  static const Color lightBlue = Color(0xFFE9EEFF);

  static const Color green = Color(0xFF15A879);
  static const Color lightGreen = Color(0xFFE7F8F1);

  static const Color red = Color(0xFFE73752);
  static const Color lightRed = Color(0xFFFFEDF1);

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF4265F0),
      Color(0xFF5654F2),
      Color(0xFF7448F8),
    ],
  );

  // ==========================================
  // TYPOGRAPHY
  // Mengikuti font global ThemeData
  // ==========================================

  static const TextStyle pageTitleStyle = TextStyle(
    color: ink,
    fontSize: 27,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.9,
  );

  static const TextStyle subtitleStyle = TextStyle(
    color: muted,
    fontSize: 13,
    height: 1.4,
  );

  static const TextStyle sectionTitleStyle = TextStyle(
    color: ink,
    fontSize: 18,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
  );

  static const TextStyle itemTitleStyle = TextStyle(
    color: ink,
    fontSize: 15,
    fontWeight: FontWeight.w800,
  );

  // ==========================================
  // VALIDASI HASIL QUIZ
  // ==========================================

  bool get _validResult => total > 0 && score >= 0 && score <= total;

  int get _correctCount => _validResult ? score : 0;

  int get _wrongCount => _validResult ? total - score : 0;

  double get _progress {
    if (!_validResult) return 0.0;

    return (score / total).clamp(0.0, 1.0).toDouble();
  }

  int get _percentage {
    return (_progress * 100).round();
  }

  List<String> get _reviewWords {
    if (!_validResult || _wrongCount == 0) {
      return const [];
    }

    final items = <String>[];
    final seen = <String>{};

    for (final item in wrongWords) {
      final value = item.trim();

      if (value.isEmpty) continue;

      final normalized = value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

      if (seen.add(normalized)) {
        items.add(value);
      }
    }

    return items;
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
  // SHADOW
  // ==========================================

  List<BoxShadow> get _cardShadow => [
        BoxShadow(
          color: const Color(0xFF8995BC).withValues(alpha: 0.10),
          blurRadius: 20,
          offset: const Offset(0, 7),
        ),
      ];

  // ==========================================
  // NAVIGASI
  // ==========================================

  void _backToLearn(BuildContext context) {
    openTab(context, 2);
  }

  void _openLibrary(BuildContext context) {
    openTab(context, 3);
  }

  // ==========================================
  // HEADER QUIZ RESULT
  // ==========================================

  Widget _buildHeader(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          elevation: 2,
          shadowColor: const Color(0x178D9AB7),
          child: InkWell(
            onTap: () => _backToLearn(context),
            borderRadius: BorderRadius.circular(18),
            child: const SizedBox(
              width: 49,
              height: 49,
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: ink,
                size: 23,
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quiz Result',
                style: pageTitleStyle,
              ),
              SizedBox(height: 4),
              Text(
                'Lihat hasil dan evaluasi latihanmu',
                style: subtitleStyle,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // CIRCULAR PROGRESS
  // ==========================================

  Widget _buildCircularScore() {
    return SizedBox(
      width: 142,
      height: 142,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(
          begin: 0.0,
          end: _progress,
        ),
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
                  backgroundColor: Colors.white.withValues(
                    alpha: 0.20,
                  ),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Colors.white,
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${(value * 100).round()}%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.7,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Skor akhir',
                    style: TextStyle(
                      color: Color(0xFFE5E7FF),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  // ==========================================
  // HERO CARD
  // ==========================================

  Widget _buildResultCard() {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: primaryGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: purple.withValues(alpha: 0.25),
            blurRadius: 27,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Dekorasi lingkaran kanan atas.
          Positioned(
            top: -75,
            right: -65,
            child: Container(
              width: 230,
              height: 230,
              decoration: BoxDecoration(
                color: Colors.white.withValues(
                  alpha: 0.07,
                ),
                shape: BoxShape.circle,
              ),
            ),
          ),

          // Dekorasi lingkaran kiri bawah.
          Positioned(
            bottom: -100,
            left: -70,
            child: Container(
              width: 230,
              height: 230,
              decoration: BoxDecoration(
                color: Colors.white.withValues(
                  alpha: 0.06,
                ),
                shape: BoxShape.circle,
              ),
            ),
          ),

          Positioned(
            top: 75,
            left: 27,
            child: Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white.withValues(
                alpha: 0.65,
              ),
              size: 24,
            ),
          ),

          Positioned(
            top: 160,
            right: 25,
            child: Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white.withValues(
                alpha: 0.50,
              ),
              size: 20,
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(
              22,
              23,
              22,
              25,
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(
                      alpha: 0.14,
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: const Text(
                    'LATIHAN SELESAI',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                _buildCircularScore(),
                const SizedBox(height: 22),
                Text(
                  _resultTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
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
                  style: const TextStyle(
                    color: Color(0xFFE5E7FF),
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
  // CARD STATISTIK
  // ==========================================

  Widget _buildStatCard({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
    required Color iconBackground,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 16,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(23),
          border: Border.all(color: border),
          boxShadow: _cardShadow,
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
              child: Icon(
                icon,
                size: 23,
                color: color,
              ),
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
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: muted,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatistics() {
    return Row(
      children: [
        _buildStatCard(
          icon: Icons.format_list_bulleted_rounded,
          value: '$total',
          label: 'Total soal',
          color: primary,
          iconBackground: lightBlue,
        ),
        const SizedBox(width: 10),
        _buildStatCard(
          icon: Icons.check_circle_rounded,
          value: '$_correctCount',
          label: 'Benar',
          color: green,
          iconBackground: lightGreen,
        ),
        const SizedBox(width: 10),
        _buildStatCard(
          icon: Icons.cancel_rounded,
          value: '$_wrongCount',
          label: 'Salah',
          color: red,
          iconBackground: lightRed,
        ),
      ],
    );
  }

  // ==========================================
  // ITEM MATERI YANG SALAH
  // ==========================================

  Widget _buildReviewItem(String item) {
    // S10 mengirimkan format:
    // Kata Inggris = arti Indonesia

    final separator = item.indexOf(' = ');

    final String word;
    final String meaning;

    if (separator >= 0) {
      word = item.substring(0, separator).trim();

      meaning = item.substring(separator + 3).trim();
    } else {
      word = item;
      meaning = '';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 14,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: lightRed,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.cancel_outlined,
              color: red,
              size: 25,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  word,
                  style: itemTitleStyle,
                ),
                if (meaning.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    meaning,
                    style: subtitleStyle,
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

  Widget _buildReviewSection() {
    final items = _reviewWords;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Perlu ditinjau',
                style: sectionTitleStyle,
              ),
            ),
            Text(
              '${items.length} materi',
              style: const TextStyle(
                color: red,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(25),
            border: Border.all(color: border),
            boxShadow: _cardShadow,
          ),
          child: items.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'Detail materi yang salah '
                    'belum tersedia.',
                    style: subtitleStyle,
                  ),
                )
              : Column(
                  children: [
                    for (int i = 0; i < items.length; i++) ...[
                      _buildReviewItem(items[i]),
                      if (i < items.length - 1)
                        const Padding(
                          padding: EdgeInsets.only(
                            left: 74,
                            right: 15,
                          ),
                          child: Divider(
                            color: border,
                            height: 1,
                          ),
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  // ==========================================
  // SEMUA JAWABAN BENAR
  // ==========================================

  Widget _buildPerfectScoreCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: lightGreen,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: green.withValues(alpha: 0.20),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 49,
            height: 49,
            decoration: BoxDecoration(
              color: green.withValues(alpha: 0.13),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.emoji_events_rounded,
              color: green,
              size: 29,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Semua jawaban benar!',
                  style: TextStyle(
                    color: green,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Tidak ada jawaban yang salah '
                  'pada sesi quiz ini.',
                  style: TextStyle(
                    color: green,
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

  Widget _buildRecommendationCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: border),
        boxShadow: _cardShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: lightBlue,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.lightbulb_outline_rounded,
              color: primary,
              size: 27,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Rekomendasi belajar',
                  style: itemTitleStyle,
                ),
                const SizedBox(height: 6),
                Text(
                  _recommendation,
                  style: const TextStyle(
                    color: muted,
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
  // ==========================================

  Widget _buildPrimaryButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Container(
      width: double.infinity,
      height: 57,
      decoration: BoxDecoration(
        gradient: primaryGradient,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: purple.withValues(alpha: 0.25),
            blurRadius: 23,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(30),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  icon,
                  color: Colors.white,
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
  // TOMBOL KEMBALI KE LEARN
  // ==========================================

  Widget _buildBackButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: OutlinedButton(
        onPressed: () => _backToLearn(context),
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          backgroundColor: Colors.white,
          side: const BorderSide(
            color: border,
            width: 1.4,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
        ),
        child: const Text(
          'Kembali ke Learn',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  // ==========================================
  // HASIL TIDAK VALID
  // ==========================================

  Widget _buildInvalidResult(
    BuildContext context,
  ) {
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
            decoration: const BoxDecoration(
              color: lightBlue,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.assignment_outlined,
              color: primary,
              size: 44,
            ),
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Hasil belum tersedia',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: ink,
            fontSize: 23,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Data hasil quiz tidak valid atau '
          'sesi latihan belum selesai.',
          textAlign: TextAlign.center,
          style: subtitleStyle,
        ),
        const SizedBox(height: 28),
        _buildPrimaryButton(
          label: 'Kembali ke Learn',
          icon: Icons.arrow_forward_rounded,
          onTap: () => _backToLearn(context),
        ),
      ],
    );
  }

  // ==========================================
  // KONTEN HASIL QUIZ
  // ==========================================

  Widget _buildResultContent(
    BuildContext context,
  ) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        20,
        18,
        20,
        28,
      ),
      children: [
        // HEADER
        _buildHeader(context),

        const SizedBox(height: 24),

        // SKOR AKHIR
        _buildResultCard(),

        const SizedBox(height: 22),

        // STATISTIK
        _buildStatistics(),

        const SizedBox(height: 25),

        // MATERI YANG SALAH
        if (_wrongCount > 0)
          _buildReviewSection()
        else
          _buildPerfectScoreCard(),

        const SizedBox(height: 22),

        // REKOMENDASI
        _buildRecommendationCard(),

        const SizedBox(height: 26),

        // TOMBOL UTAMA
        _buildPrimaryButton(
          label: _wrongCount > 0 ? 'Review Kosakata' : 'Buka Library',
          icon: Icons.arrow_forward_rounded,
          onTap: () => _openLibrary(context),
        ),

        const SizedBox(height: 13),

        // KEMBALI KE LEARN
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
    final embedded = MainTabShell.isEmbedded(context);

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: _validResult
            ? _buildResultContent(context)
            : _buildInvalidResult(context),
      ),

      // Hindari bottom navigation ganda.
      bottomNavigationBar: embedded
          ? null
          : BottomNav(
              currentIndex: 2,
              onChanged: (index) {
                openTab(context, index);
              },
            ),
    );
  }
}
