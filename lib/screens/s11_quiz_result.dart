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
    return TextStyle(
      color: colors.muted,
      fontSize: 13,
      height: 1.4,
    );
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

      final normalized = value.toLowerCase().replaceAll(
            RegExp(r'\s+'),
            ' ',
          );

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

  List<BoxShadow> _cardShadow(
    AppThemeColors colors,
  ) {
    return [
      BoxShadow(
        color: colors.muted.withValues(
          alpha: 0.10,
        ),
        blurRadius: 20,
        offset: const Offset(0, 7),
      ),
    ];
  }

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
    final colors = context.appColors;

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
            onTap: () => _backToLearn(context),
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
                'Quiz Result',
                style: _pageTitleStyle(colors),
              ),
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
  // ==========================================

  Widget _buildCircularScore(
    AppThemeColors colors,
  ) {
    return SizedBox(
      width: 142,
      height: 142,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(
          begin: 0.0,
          end: _progress,
        ),
        duration: const Duration(
          milliseconds: 850,
        ),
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
                  backgroundColor: colors.white.withValues(
                    alpha: 0.20,
                  ),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    colors.white,
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${(value * 100).round()}%',
                    style: TextStyle(
                      color: colors.white,
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.7,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Skor akhir',
                    style: TextStyle(
                      color: colors.white.withValues(
                        alpha: 0.88,
                      ),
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

  Widget _buildResultCard(
    AppThemeColors colors,
  ) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: colors.primaryGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: colors.brandSecondary.withValues(
              alpha: 0.25,
            ),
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
                color: colors.white.withValues(
                  alpha: 0.07,
                ),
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
                color: colors.white.withValues(
                  alpha: 0.06,
                ),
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
              color: colors.white.withValues(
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
              color: colors.white.withValues(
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
                // ==================================
                // LABEL LATIHAN SELESAI
                // ==================================

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.white.withValues(
                      alpha: 0.14,
                    ),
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
                    color: colors.white.withValues(
                      alpha: 0.88,
                    ),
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
    required AppThemeColors colors,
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
          color: colors.surface,
          borderRadius: BorderRadius.circular(23),
          border: Border.all(
            color: colors.border,
          ),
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
              style: TextStyle(
                color: colors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // STATISTIK HASIL QUIZ
  // ==========================================

  Widget _buildStatistics(
    AppThemeColors colors,
  ) {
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
  // ==========================================

  Widget _buildReviewItem(
    AppThemeColors colors,
    String item,
  ) {
    // S10 mengirimkan format:
    // Kata Inggris = arti Indonesia

    final separator = item.indexOf(' = ');

    final String word;
    final String meaning;

    if (separator >= 0) {
      word = item
          .substring(
            0,
            separator,
          )
          .trim();

      meaning = item
          .substring(
            separator + 3,
          )
          .trim();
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
              color: colors.errorBackground,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              Icons.cancel_outlined,
              color: colors.error,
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
                  style: _itemTitleStyle(colors),
                ),
                if (meaning.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    meaning,
                    style: _subtitleStyle(colors),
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

  Widget _buildReviewSection(
    AppThemeColors colors,
  ) {
    final items = _reviewWords;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Perlu ditinjau',
                style: _sectionTitleStyle(colors),
              ),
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
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(25),
            border: Border.all(
              color: colors.border,
            ),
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
                      _buildReviewItem(
                        colors,
                        items[i],
                      ),
                      if (i < items.length - 1)
                        Padding(
                          padding: const EdgeInsets.only(
                            left: 74,
                            right: 15,
                          ),
                          child: Divider(
                            color: colors.border,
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

  Widget _buildPerfectScoreCard(
    AppThemeColors colors,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.successBackground,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: colors.success.withValues(
            alpha: 0.20,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 49,
            height: 49,
            decoration: BoxDecoration(
              color: colors.success.withValues(
                alpha: 0.13,
              ),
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

  Widget _buildRecommendationCard(
    AppThemeColors colors,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: colors.border,
        ),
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
                Text(
                  'Rekomendasi belajar',
                  style: _itemTitleStyle(colors),
                ),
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
  // ==========================================

  Widget _buildPrimaryButton({
    required AppThemeColors colors,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Container(
      width: double.infinity,
      height: 57,
      decoration: BoxDecoration(
        gradient: colors.primaryGradient,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: colors.brandSecondary.withValues(
              alpha: 0.25,
            ),
            blurRadius: 23,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: colors.transparent,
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
                  style: TextStyle(
                    color: colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  icon,
                  color: colors.white,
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

  Widget _buildBackButton(
    BuildContext context,
  ) {
    final colors = context.appColors;

    return SizedBox(
      width: double.infinity,
      height: 54,
      child: OutlinedButton(
        onPressed: () => _backToLearn(context),
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.primary,
          backgroundColor: colors.surface,
          side: BorderSide(
            color: colors.border,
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
    final colors = context.appColors;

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

        _buildPrimaryButton(
          colors: colors,
          label: _wrongCount > 0 ? 'Review Kosakata' : 'Buka Library',
          icon: Icons.arrow_forward_rounded,
          onTap: () => _openLibrary(context),
        ),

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

    return Scaffold(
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
                openTab(context, index);
              },
            ),
    );
  }
}
