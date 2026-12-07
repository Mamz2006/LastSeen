import 'dart:async';

import 'package:flutter/material.dart';

import '../nav.dart';
import '../services/learning_store.dart';
import '../services/quiz_history_store.dart';
import '../theme/theme_extensions.dart';

import 's09_quiz_setup.dart';
import 's11_quiz_result.dart';
import 's12_vocabulary_review.dart';

// ===============================================
// LASTSEEN - SMART LEARNING
// Target dipilih satu kali oleh pengguna.
// Mendukung sistem tema terpusat.
//
// UPDATE SEBELUMNYA:
// - Api streak abu-abu jika streak masih 0.
// - Api streak gradient kuning dan oranye
//   jika streak sudah aktif.
// - Mendukung Light Mode dan Dark Mode.
// - Sinkronisasi otomatis LearningStore.
// - Perbaikan deprecated TickerMode.
// - Pencegahan dialog ganda.
// - Pencegahan navigasi ganda.
// - Learning Progress mendukung scroll.
//
// UPDATE QUIZ HISTORY:
// - Integrasi QuizHistoryStore.
// - Statistik hasil Quiz.
// - Total sesi Quiz.
// - Rata-rata skor.
// - Skor tertinggi.
// - Riwayat Quiz terbaru terlebih dahulu.
// - Membuka kembali hasil Quiz melalui S11.
// - Sinkronisasi otomatis riwayat Quiz.
// - Loading, empty state, dan error state.
//
// Data belajar menggunakan LearningStore.
// Data Quiz menggunakan QuizHistoryStore.
//
// Tidak menggunakan data dummy.
// Tidak mengubah streak dan target harian.
// ===============================================

class S08LearnDashboard extends StatefulWidget {
  const S08LearnDashboard({super.key});

  @override
  State<S08LearnDashboard> createState() => _S08LearnDashboardState();
}

class _S08LearnDashboardState extends State<S08LearnDashboard>
    with WidgetsBindingObserver {
  // ===========================================
  // SISTEM TEMA TERPUSAT
  // ===========================================

  AppThemeColors get colors => context.appColors;

  LearningSnapshot? _data;

  bool _loading = true;

  bool _loadingNow = false;

  bool _reloadPending = false;

  bool _tabVisible = false;

  bool _foreground = true;

  bool _goalPickerOpen = false;

  bool _firstPickerOffered = false;

  bool _navigationBusy = false;

  bool _progressOpen = false;

  // ===========================================
  // STREAK BELAJAR
  //
  // Menggunakan data asli dari LearningStore.
  //
  // 0 hari:
  // - Api abu-abu.
  // - Background netral.
  // - Teks abu-abu.
  //
  // Lebih dari 0 hari:
  // - Api gradient kuning dan oranye.
  // - Background oranye lembut.
  // - Teks oranye.
  // ===========================================

  int get _streakDays => _data?.streakDays ?? 0;

  bool get _hasStreakProgress => _streakDays > 0;

  // ===========================================
  // WARNA BACKGROUND STREAK
  // ===========================================

  Color get _streakBackground {
    if (_hasStreakProgress) {
      return colors.warningBackground;
    }

    return context.isDarkMode
        ? const Color(0xFF252C3E)
        : const Color(0xFFF1F3F6);
  }

  // ===========================================
  // WARNA TEKS STREAK
  // ===========================================

  Color get _streakTextColor {
    if (_hasStreakProgress) {
      return colors.warning;
    }

    return colors.muted;
  }

  // ===========================================
  // GRADIENT API STREAK
  //
  // Aktif:
  // Kuning -> Oranye -> Oranye tua.
  //
  // Tidak aktif:
  // Abu-abu terang -> Abu-abu gelap.
  // ===========================================

  List<Color> get _streakFireGradient {
    if (_hasStreakProgress) {
      return const [Color(0xFFFFD43B), Color(0xFFFF9600), Color(0xFFFF7800)];
    }

    if (context.isDarkMode) {
      return const [Color(0xFFA1AAC3), Color(0xFF8993AA), Color(0xFF69748D)];
    }

    return const [Color(0xFFD1D5DB), Color(0xFFADB5C2), Color(0xFF929CAD)];
  }

  // ===========================================
  // VALIDASI HALAMAN AKTIF
  // ===========================================

  bool get _isPageActive {
    if (!mounted || !_tabVisible || !_foreground) {
      return false;
    }

    return ModalRoute.of(context)?.isCurrent ?? true;
  }

  // ===========================================
  // LIFECYCLE
  // ===========================================

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    // =========================================
    // LISTENER LEARNING STORE
    //
    // Memperbarui dashboard secara otomatis
    // ketika kosakata atau progres berubah.
    // =========================================

    LearningStore.changes.addListener(_onLearningChanged);

    unawaited(_reload());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // =========================================
    // API TICKERMODE TERBARU
    // =========================================

    final visible = TickerMode.valuesOf(context).enabled;

    if (visible != _tabVisible) {
      _tabVisible = visible;

      if (visible) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _tabVisible) {
            unawaited(_reload());
          }
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;

    if (_foreground) {
      unawaited(_reload());
    }
  }

  // ===========================================
  // LEARNING STORE CHANGED
  // ===========================================

  void _onLearningChanged() {
    if (!mounted) return;

    unawaited(_reload());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    LearningStore.changes.removeListener(_onLearningChanged);

    super.dispose();
  }

  // ===========================================
  // MEMUAT DATA BELAJAR
  //
  // Jika permintaan reload datang saat
  // proses sebelumnya masih berjalan,
  // lakukan reload kembali setelah selesai.
  //
  // Mencegah data dashboard tertinggal.
  // ===========================================

  Future<void> _reload() async {
    if (!mounted) return;

    if (_loadingNow) {
      _reloadPending = true;

      return;
    }

    _loadingNow = true;

    try {
      do {
        _reloadPending = false;

        try {
          final snapshot = await LearningStore.load();

          if (!mounted) return;

          setState(() {
            _data = snapshot;

            _loading = false;
          });
        } catch (error) {
          debugPrint('Gagal memuat data belajar: $error');

          if (!mounted) return;

          setState(() {
            _loading = false;
          });

          if (_isPageActive) {
            _showMessage('Gagal memuat data belajar.');
          }
        }
      } while (mounted && _reloadPending);
    } finally {
      _loadingNow = false;
    }

    if (mounted) {
      _offerFirstGoalPicker();
    }
  }

  // ===========================================
  // PESAN
  // ===========================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ===========================================
  // PILIH TARGET HANYA SATU KALI
  // ===========================================

  void _offerFirstGoalPicker() {
    if (!_isPageActive ||
        _data == null ||
        _data?.dailyGoal != null ||
        _firstPickerOffered ||
        _goalPickerOpen ||
        _navigationBusy ||
        _progressOpen) {
      return;
    }

    _firstPickerOffered = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      if (_isPageActive &&
          _data?.dailyGoal == null &&
          !_goalPickerOpen &&
          !_navigationBusy &&
          !_progressOpen) {
        unawaited(_chooseGoal());
      } else {
        _firstPickerOffered = false;
      }
    });
  }

  // ===========================================
  // PILIH TARGET
  //
  // Status dialog dikunci sebelum
  // melakukan operasi asynchronous.
  //
  // Mencegah dialog muncul dua kali
  // akibat pengguna menekan tombol
  // secara berulang.
  // ===========================================

  Future<void> _chooseGoal() async {
    if (_goalPickerOpen || !_isPageActive) {
      return;
    }

    _goalPickerOpen = true;

    try {
      // Jika target sudah tersimpan,
      // tidak tampilkan pilihan lagi.

      final existing = await LearningStore.getDailyGoal();

      if (!mounted || !_isPageActive) {
        return;
      }

      if (existing != null) {
        await _reload();

        return;
      }

      final selected = await showDailyGoalPicker(context);

      if (!mounted || selected == null) {
        return;
      }

      await LearningStore.chooseGoalOnce(selected);

      if (mounted) {
        await _reload();
      }
    } catch (error) {
      debugPrint('Gagal menyimpan target belajar: $error');

      _showMessage('Gagal menyimpan target belajar.');
    } finally {
      _goalPickerOpen = false;
    }
  }

  // ===========================================
  // VALIDASI TARGET BELAJAR
  // ===========================================

  Future<bool> _ensureGoal() async {
    if (!mounted) return false;

    try {
      final existing = await LearningStore.getDailyGoal();

      if (!mounted || !_isPageActive) {
        return false;
      }

      if (existing != null) {
        return true;
      }

      await _chooseGoal();

      if (!mounted || !_isPageActive) {
        return false;
      }

      final selected = await LearningStore.getDailyGoal();

      return mounted && _isPageActive && selected != null;
    } catch (error) {
      debugPrint('Gagal memeriksa target belajar: $error');

      _showMessage('Target belajar belum berhasil dimuat.');

      return false;
    }
  }

  // ===========================================
  // NAVIGASI
  //
  // Mencegah halaman Review dan Quiz
  // terbuka berulang ketika tombol
  // ditekan beberapa kali.
  // ===========================================

  bool get _canNavigate {
    return _isPageActive &&
        !_navigationBusy &&
        !_goalPickerOpen &&
        !_progressOpen;
  }

  Future<void> _openFlashcards({int initialFilter = 0}) async {
    if (!_canNavigate) return;

    _navigationBusy = true;

    try {
      if (!await _ensureGoal()) {
        return;
      }

      if (!mounted || !_isPageActive) {
        return;
      }

      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => S12VocabularyReview(initialFilter: initialFilter),
        ),
      );

      if (mounted) {
        await _reload();
      }
    } catch (error) {
      debugPrint('Gagal membuka flashcard: $error');

      _showMessage('Halaman belajar belum dapat dibuka.');
    } finally {
      _navigationBusy = false;
    }
  }

  // ===========================================
  // MEMBUKA QUIZ SETUP
  //
  // Integrasi dataset tetap dilakukan
  // pada tahap berikutnya.
  //
  // Tidak memasukkan materi dummy.
  // ===========================================

  Future<void> _openQuiz() async {
    if (!_canNavigate) return;

    _navigationBusy = true;

    try {
      if (!await _ensureGoal()) {
        return;
      }

      if (!mounted || !_isPageActive) {
        return;
      }

      await Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const S09QuizSetup()));

      if (mounted) {
        await _reload();
      }
    } catch (error) {
      debugPrint('Gagal membuka Quiz: $error');

      _showMessage('Halaman Quiz belum dapat dibuka.');
    } finally {
      _navigationBusy = false;
    }
  }

  // ===========================================
  // IKON API STREAK
  //
  // Desain api asli tetap digunakan.
  //
  // Warna berubah berdasarkan jumlah streak.
  // ===========================================

  Widget _buildStreakFire() {
    return ShaderMask(
      shaderCallback: (bounds) {
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: _streakFireGradient,
        ).createShader(bounds);
      },
      blendMode: BlendMode.srcIn,
      child: const Icon(
        Icons.local_fire_department_rounded,
        color: Colors.white,
        size: 22,
      ),
    );
  }

  // ===========================================
  // STREAK BADGE
  //
  // Ukuran dan posisi mengikuti desain asli.
  //
  // Tidak aktif = abu-abu.
  // Aktif = kuning dan oranye.
  // ===========================================

  Widget _buildStreakBadge() {
    return Tooltip(
      message: _hasStreakProgress
          ? 'Streak belajar aktif: '
                '$_streakDays hari'
          : 'Belum ada streak belajar',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: _streakBackground,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildStreakFire(),

            const SizedBox(width: 5),

            Text(
              '$_streakDays hari',
              style: TextStyle(
                color: _streakTextColor,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================
  // HEADER
  // ===========================================

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Smart Learning',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.9,
                ),
              ),
            ),

            const SizedBox(width: 8),

            // =================================
            // STREAK BELAJAR
            //
            // Warna mengikuti data LearningStore.
            // =================================
            _buildStreakBadge(),
          ],
        ),

        const SizedBox(height: 4),

        Text(
          'Latihan yang mengikuti progres belajarmu.',
          style: TextStyle(color: colors.muted, fontSize: 13),
        ),
      ],
    );
  }

  // ===========================================
  // CIRCULAR PROGRESS
  // ===========================================

  Widget _buildCircularProgress() {
    final progress = (_data?.progress ?? 0.0).clamp(0.0, 1.0).toDouble();

    final percentage = (progress * 100).round();

    return SizedBox(
      width: 85,
      height: 85,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 8,
              strokeCap: StrokeCap.round,
              backgroundColor: colors.white.withValues(alpha: 0.22),
              valueColor: AlwaysStoppedAnimation<Color>(colors.white),
            ),
          ),

          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$percentage%',
                style: TextStyle(
                  color: colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),

              const SizedBox(height: 3),

              const Text(
                'selesai',
                style: TextStyle(color: Color(0xFFE1E7FF), fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================
  // KARTU TARGET HARIAN
  // ===========================================

  Widget _buildDailyTarget() {
    final goal = _data?.dailyGoal;

    final today = _data?.learnedToday ?? 0;

    String motivation;

    if (goal == null) {
      motivation = 'Pilih target belajar harianmu.';
    } else if (today == 0) {
      motivation = 'Mulai belajar untuk mencapai target harianmu!';
    } else if (today < goal) {
      motivation =
          'Tinggal ${goal - today} kata lagi, '
          'kamu pasti bisa!';
    } else {
      motivation = 'Hebat! Target hari ini tercapai!';
    }

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        // Gradient utama LastSeen tetap sama.

        gradient: colors.primaryGradient,

        borderRadius: BorderRadius.circular(28),

        boxShadow: [
          BoxShadow(
            color: colors.brandPrimary.withValues(alpha: 0.22),
            blurRadius: 25,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          // =================================
          // DEKORASI LINGKARAN ATAS
          // =================================

          Positioned(
            top: -105,
            right: -80,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                color: colors.white.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
            ),
          ),

          // =================================
          // DEKORASI LINGKARAN BAWAH
          // =================================
          Positioned(
            bottom: -130,
            left: -90,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                color: colors.white.withValues(alpha: 0.06),
                shape: BoxShape.circle,
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      color: Colors.white,
                      size: 20,
                    ),

                    SizedBox(width: 9),

                    Text(
                      'TARGET HARI INI',
                      style: TextStyle(
                        color: Color(0xFFDCE4FF),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 19),

                Row(
                  children: [
                    Expanded(
                      child: goal == null
                          ? Text(
                              'Belum ditentukan',
                              style: TextStyle(
                                color: colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '$today',
                                    style: TextStyle(
                                      color: colors.white,
                                      fontSize: 51,
                                      fontWeight: FontWeight.w900,
                                      height: 1,
                                    ),
                                  ),

                                  const SizedBox(width: 8),

                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Text(
                                      '/ $goal kosakata',
                                      style: const TextStyle(
                                        color: Color(0xFFDCE3FF),
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),

                    const SizedBox(width: 12),

                    _buildCircularProgress(),
                  ],
                ),

                const SizedBox(height: 13),

                Text(
                  motivation,
                  style: const TextStyle(
                    color: Color(0xFFE8ECFF),
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),

                const SizedBox(height: 22),

                // =================================
                // TOMBOL LANJUT BELAJAR
                // =================================
                // Tetap putih karena berada di atas
                // kartu gradient utama LastSeen.
                // =================================
                Material(
                  color: colors.white,
                  borderRadius: BorderRadius.circular(30),
                  child: InkWell(
                    onTap: goal == null ? _chooseGoal : () => _openFlashcards(),
                    borderRadius: BorderRadius.circular(30),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            goal == null
                                ? 'Pilih target belajar'
                                : 'Lanjut belajar',
                            style: TextStyle(
                              color: colors.brandPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),

                          const SizedBox(width: 16),

                          Icon(
                            Icons.arrow_forward_rounded,
                            color: colors.brandPrimary,
                            size: 21,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================
  // KARTU STATISTIK
  // ===========================================

  Widget _statCard({
    required IconData icon,
    required int count,
    required String label,
    required Color accent,
    required Color iconBackground,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(23),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(23),
          child: Container(
            constraints: const BoxConstraints(minHeight: 122),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: colors.border, width: 1.2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 36,
                  width: 36,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: accent, size: 23),
                ),

                const SizedBox(height: 9),

                Text(
                  '$count',
                  style: TextStyle(
                    color: colors.ink,
                    fontSize: 27,
                    fontWeight: FontWeight.w900,
                  ),
                ),

                const SizedBox(height: 3),

                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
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

  Widget _buildStats() {
    return Row(
      children: [
        // =================================
        // KOSAKATA DISIMPAN
        // =================================

        _statCard(
          icon: Icons.bookmark_border_rounded,
          count: _data?.savedCount ?? 0,
          label: 'Disimpan',
          accent: colors.primary,
          iconBackground: colors.selected,
          onTap: () => _openFlashcards(),
        ),

        const SizedBox(width: 10),

        // =================================
        // KOSAKATA DIKUASAI
        // =================================
        _statCard(
          icon: Icons.check_circle_outline_rounded,
          count: _data?.masteredCount ?? 0,
          label: 'Dikuasai',
          accent: colors.success,
          iconBackground: colors.successBackground,
          onTap: () => _openFlashcards(initialFilter: 2),
        ),

        const SizedBox(width: 10),

        // =================================
        // KOSAKATA REVIEW
        // =================================
        _statCard(
          icon: Icons.refresh_rounded,
          count: _data?.reviewCount ?? 0,
          label: 'Review',
          accent: colors.warning,
          iconBackground: colors.warningBackground,
          onTap: () => _openFlashcards(initialFilter: 1),
        ),
      ],
    );
  }

  // ===========================================
  // KARTU REKOMENDASI
  // ===========================================

  Widget _recommendation({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color accent,
    required Color iconBackground,
    required VoidCallback onTap,
    bool priority = false,
  }) {
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.border, width: 1.2),
          ),
          child: Row(
            children: [
              // =================================
              // IKON REKOMENDASI
              // =================================

              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(icon, color: accent, size: 27),
              ),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: colors.ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),

                        // =================================
                        // LABEL PRIORITAS REVIEW
                        // =================================
                        if (priority)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: colors.warningBackground,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Prioritas',
                              style: TextStyle(
                                color: colors.warning,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 6),

                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              CircleAvatar(
                radius: 18,
                backgroundColor: colors.background,
                child: Icon(Icons.chevron_right_rounded, color: colors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================
  // LEARNING PROGRESS
  //
  // Statistik kosakata tetap menggunakan
  // LearningStore.
  //
  // Statistik Quiz menggunakan
  // QuizHistoryStore secara terpisah.
  //
  // Bottom sheet mendukung scroll
  // untuk mencegah overflow pada
  // layar perangkat yang lebih kecil.
  // ===========================================

  Future<void> _showLearningProgress() async {
    if (!_canNavigate) return;

    final data = _data;

    if (data == null) return;

    _progressOpen = true;

    try {
      final openHistory = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: colors.transparent,
        isScrollControlled: true,
        useSafeArea: true,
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
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // =================================
                    // JUDUL LEARNING PROGRESS
                    // =================================

                    Text(
                      'Learning Progress',
                      style: TextStyle(
                        color: sheetColors.ink,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 18),

                    // =================================
                    // TARGET HARIAN
                    // =================================
                    Text(
                      data.dailyGoal == null
                          ? 'Target belum dipilih'
                          : 'Target: '
                                '${data.learnedToday}'
                                '/${data.dailyGoal} kata',
                      style: TextStyle(color: sheetColors.muted),
                    ),

                    const SizedBox(height: 10),

                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: data.progress.clamp(0.0, 1.0).toDouble(),
                        minHeight: 9,
                        backgroundColor: sheetColors.border,
                        color: sheetColors.primary,
                      ),
                    ),

                    const SizedBox(height: 22),

                    Text(
                      'Disimpan: '
                      '${data.savedCount} kata',
                      style: TextStyle(color: sheetColors.ink),
                    ),

                    const SizedBox(height: 12),

                    Text(
                      'Dikuasai: '
                      '${data.masteredCount} kata',
                      style: TextStyle(color: sheetColors.ink),
                    ),

                    const SizedBox(height: 12),

                    Text(
                      'Perlu review: '
                      '${data.reviewCount} kata',
                      style: TextStyle(color: sheetColors.ink),
                    ),

                    const SizedBox(height: 12),

                    Text(
                      'Streak: '
                      '${data.streakDays} hari',
                      style: TextStyle(color: sheetColors.ink),
                    ),

                    // =================================
                    // PEMISAH STATISTIK QUIZ
                    // =================================
                    const SizedBox(height: 22),

                    Divider(color: sheetColors.border, height: 1),

                    const SizedBox(height: 22),

                    // =================================
                    // STATISTIK QUIZ
                    //
                    // Dibaca secara langsung dari
                    // QuizHistoryStore.
                    //
                    // Tidak memengaruhi LearningStore.
                    // =================================
                    const _QuizProgressSummary(),

                    const SizedBox(height: 18),

                    // =================================
                    // AKSES RIWAYAT QUIZ
                    //
                    // Tutup bottom sheet terlebih
                    // dahulu sebelum membuka halaman.
                    // =================================
                    _QuizHistoryEntry(
                      onTap: () {
                        if (ModalRoute.of(sheetContext)?.isCurrent != true) {
                          return;
                        }

                        Navigator.of(sheetContext).pop(true);
                      },
                    ),

                    const SizedBox(height: 4),
                  ],
                ),
              ),
            ),
          );
        },
      );

      // ======================================
      // MEMBUKA HALAMAN RIWAYAT
      //
      // Dialog Learning Progress ditutup
      // sebelum halaman riwayat dibuka.
      //
      // _progressOpen tetap aktif agar
      // tidak ada navigasi ganda.
      // ======================================

      if (!mounted || openHistory != true || !_isPageActive) {
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const _QuizHistoryPage()),
      );

      if (mounted) {
        await _reload();
      }
    } catch (error) {
      debugPrint('Gagal membuka Learning Progress: $error');

      _showMessage('Learning Progress belum dapat dibuka.');
    } finally {
      _progressOpen = false;
    }
  }

  // ===========================================
  // TOMBOL MULAI QUIZ
  // ===========================================

  Widget _buildQuizButton() {
    return Container(
      height: 58,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF4365F2), Color(0xFF7249F8)],
        ),
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: colors.brandPrimary.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Material(
        color: colors.transparent,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          onTap: _openQuiz,
          borderRadius: BorderRadius.circular(30),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: Color(0xFF8891FF),
                child: Icon(Icons.play_arrow_rounded, color: Colors.white),
              ),

              SizedBox(width: 12),

              Text(
                'Mulai Quiz',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================
  // NAVIGASI BAWAH CADANGAN
  // ===========================================

  Widget _buildBottomNavigation() {
    const icons = [
      Icons.translate_rounded,
      Icons.document_scanner_outlined,
      Icons.school_outlined,
      Icons.menu_book_outlined,
      Icons.settings_outlined,
    ];

    const labels = ['Translate', 'Scan', 'Learn', 'Library', 'Settings'];

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 9, 8, 8),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: List.generate(5, (index) {
          final active = index == 2;

          return Expanded(
            child: InkWell(
              onTap: () {
                if (active ||
                    _navigationBusy ||
                    _goalPickerOpen ||
                    _progressOpen) {
                  return;
                }

                openTab(context, index);
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 51,
                    height: 35,
                    decoration: BoxDecoration(
                      color: active ? colors.selected : colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      icons[index],
                      color: active ? colors.primary : colors.muted,
                    ),
                  ),

                  const SizedBox(height: 5),

                  FittedBox(
                    child: Text(
                      labels[index],
                      style: TextStyle(
                        color: active ? colors.primary : colors.muted,
                        fontSize: 11,
                        fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  // ===========================================
  // BUILD
  // ===========================================

  @override
  Widget build(BuildContext context) {
    final embedded = MainTabShell.isEmbedded(context);

    final reviewCount = _data?.reviewCount ?? 0;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _loading
                  // =================================
                  // LOADING DATA BELAJAR
                  // =================================
                  ? Center(
                      child: CircularProgressIndicator(color: colors.primary),
                    )
                  // =================================
                  // GAGAL MEMUAT DATA
                  // =================================
                  : _data == null
                  ? Center(
                      child: TextButton(
                        onPressed: _reload,
                        child: const Text('Coba muat ulang'),
                      ),
                    )
                  // =================================
                  // SMART LEARNING DASHBOARD
                  // =================================
                  : ListView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 25),
                      children: [
                        // HEADER

                        _buildHeader(),

                        const SizedBox(height: 22),

                        // TARGET BELAJAR HARIAN
                        _buildDailyTarget(),

                        const SizedBox(height: 18),

                        // STATISTIK BELAJAR
                        _buildStats(),

                        const SizedBox(height: 23),

                        // =================================
                        // REKOMENDASI ADAPTIF
                        // =================================
                        Row(
                          children: [
                            Text(
                              'Rekomendasi adaptif',
                              style: TextStyle(
                                color: colors.ink,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),

                            const SizedBox(width: 8),

                            Icon(
                              Icons.auto_awesome_rounded,
                              color: colors.secondary,
                              size: 20,
                            ),
                          ],
                        ),

                        const SizedBox(height: 13),

                        // =================================
                        // REKOMENDASI REVIEW
                        // =================================
                        _recommendation(
                          icon: Icons.refresh_rounded,
                          title: 'Review $reviewCount kata',
                          subtitle: reviewCount == 0
                              ? 'Belum ada kata yang perlu diulang'
                              : 'Kosakata yang perlu diulang',
                          accent: colors.warning,
                          iconBackground: colors.warningBackground,
                          priority: reviewCount > 0,
                          onTap: () => _openFlashcards(initialFilter: 1),
                        ),

                        const SizedBox(height: 12),

                        // =================================
                        // REKOMENDASI QUIZ
                        // =================================
                        _recommendation(
                          icon: Icons.quiz_rounded,
                          title: 'Quiz dari Kamus/Phrasebook',
                          subtitle: 'Latihan kosakata dan frasa pilihanmu',
                          accent: colors.secondary,
                          iconBackground: colors.infoBackground,
                          onTap: _openQuiz,
                        ),

                        const SizedBox(height: 12),

                        // =================================
                        // REKOMENDASI LEARNING PROGRESS
                        // =================================
                        _recommendation(
                          icon: Icons.bar_chart_rounded,
                          title: 'Learning Progress',
                          subtitle: 'Pantau statistik dan kelemahan',
                          accent: context.isDarkMode
                              ? const Color(0xFF66D9E8)
                              : const Color(0xFF12A4B7),
                          iconBackground: context.isDarkMode
                              ? const Color(0xFF19363F)
                              : const Color(0xFFDFF5F7),
                          onTap: _showLearningProgress,
                        ),

                        const SizedBox(height: 20),

                        // =================================
                        // TOMBOL MULAI QUIZ
                        // =================================
                        _buildQuizButton(),
                      ],
                    ),
            ),

            // =================================
            // PENCEGAHAN NAVIGASI GANDA
            // =================================
            if (!embedded) _buildBottomNavigation(),
          ],
        ),
      ),
    );
  }
}

// ===============================================
// QUIZ PROGRESS SUMMARY
//
// Widget internal untuk statistik Quiz
// pada bottom sheet Learning Progress.
//
// Membaca QuizHistoryStore secara independen.
//
// Tidak menghambat statistik LearningStore
// jika riwayat Quiz gagal dimuat.
// ===============================================

class _QuizProgressSummary extends StatefulWidget {
  const _QuizProgressSummary();

  @override
  State<_QuizProgressSummary> createState() => _QuizProgressSummaryState();
}

class _QuizProgressSummaryState extends State<_QuizProgressSummary> {
  // ===========================================
  // DATA STATISTIK QUIZ
  // ===========================================

  late Future<QuizHistorySnapshot> _future;

  // ===========================================
  // LIFECYCLE
  // ===========================================

  @override
  void initState() {
    super.initState();

    _future = QuizHistoryStore.getSnapshot();

    QuizHistoryStore.changes.addListener(_reload);
  }

  @override
  void dispose() {
    QuizHistoryStore.changes.removeListener(_reload);

    super.dispose();
  }

  // ===========================================
  // REFRESH STATISTIK
  //
  // Statistik diperbarui ketika hasil
  // Quiz disimpan atau dihapus.
  // ===========================================

  void _reload() {
    if (!mounted) return;

    setState(() {
      _future = QuizHistoryStore.getSnapshot();
    });
  }

  // ===========================================
  // KARTU STATISTIK QUIZ
  // ===========================================

  Widget _buildStat({
    required AppThemeColors colors,
    required String label,
    required String value,
    required IconData icon,
    required Color accent,
    required Color background,
  }) {
    return Expanded(
      child: Semantics(
        label: '$label: $value',
        child: ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 13),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(17),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: accent, size: 22),

                const SizedBox(height: 9),

                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: TextStyle(
                      color: accent,
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),

                const SizedBox(height: 4),

                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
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

  // ===========================================
  // LOADING
  // ===========================================

  Widget _buildLoading(AppThemeColors colors) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colors.primary,
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Text(
              'Memuat statistik Quiz...',
              style: TextStyle(color: colors.muted, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================
  // ERROR STATISTIK
  //
  // Tidak menampilkan angka palsu
  // jika data gagal dimuat.
  // ===========================================

  Widget _buildError(AppThemeColors colors) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.errorBackground,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline_rounded, color: colors.error, size: 23),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  'Statistik Quiz belum '
                  'berhasil dimuat.',
                  style: TextStyle(
                    color: colors.error,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 5),

          TextButton(onPressed: _reload, child: const Text('Coba muat ulang')),
        ],
      ),
    );
  }

  // ===========================================
  // STATISTIK AKTUAL
  //
  // Jika belum pernah mengerjakan Quiz:
  // Total Quiz = 0.
  // Rata-rata dan skor tertinggi = —.
  //
  // Tanda — membedakan belum ada data
  // dengan hasil Quiz bernilai 0%.
  // ===========================================

  Widget _buildStatistics(AppThemeColors colors, QuizHistorySnapshot snapshot) {
    final hasHistory = snapshot.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _buildStat(
              colors: colors,
              label: 'Total Quiz',
              value: '${snapshot.totalQuizzes}',
              icon: Icons.assignment_outlined,
              accent: colors.primary,
              background: colors.selected,
            ),

            const SizedBox(width: 8),

            _buildStat(
              colors: colors,
              label: 'Rata-rata',
              value: hasHistory ? '${snapshot.averagePercentage}%' : '—',
              icon: Icons.bar_chart_rounded,
              accent: colors.secondary,
              background: colors.infoBackground,
            ),

            const SizedBox(width: 8),

            _buildStat(
              colors: colors,
              label: 'Tertinggi',
              value: hasHistory ? '${snapshot.highestScore}%' : '—',
              icon: Icons.emoji_events_outlined,
              accent: colors.warning,
              background: colors.warningBackground,
            ),
          ],
        ),

        if (!hasHistory) ...[
          const SizedBox(height: 12),

          Text(
            'Belum ada hasil Quiz. '
            'Selesaikan latihan pertamamu '
            'untuk melihat statistik.',
            style: TextStyle(color: colors.muted, fontSize: 12, height: 1.5),
          ),
        ],
      ],
    );
  }

  // ===========================================
  // BUILD
  // ===========================================

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Statistik Quiz',
          style: TextStyle(
            color: colors.ink,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),

        const SizedBox(height: 13),

        FutureBuilder<QuizHistorySnapshot>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return _buildLoading(colors);
            }

            if (snapshot.hasError || !snapshot.hasData) {
              return _buildError(colors);
            }

            return _buildStatistics(colors, snapshot.data!);
          },
        ),
      ],
    );
  }
}

// ===============================================
// TOMBOL AKSES RIWAYAT QUIZ
//
// Ditampilkan di Learning Progress.
//
// Tidak menambahkan menu utama baru.
// ===============================================

class _QuizHistoryEntry extends StatelessWidget {
  final VoidCallback onTap;

  const _QuizHistoryEntry({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Material(
      color: colors.background,
      borderRadius: BorderRadius.circular(21),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(21),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(21),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 45,
                height: 45,
                decoration: BoxDecoration(
                  color: colors.selected,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  Icons.history_rounded,
                  color: colors.primary,
                  size: 27,
                ),
              ),

              const SizedBox(width: 13),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Riwayat Quiz',
                      style: TextStyle(
                        color: colors.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 5),

                    Text(
                      'Lihat hasil latihan sebelumnya',
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              Icon(Icons.chevron_right_rounded, color: colors.muted, size: 25),
            ],
          ),
        ),
      ),
    );
  }
}

// ===============================================
// HALAMAN RIWAYAT QUIZ
//
// Widget internal dalam file S08.
//
// Tidak perlu membuat file screen baru.
//
// FITUR:
// - Membaca riwayat dari QuizHistoryStore.
// - Menampilkan sesi terbaru terlebih dahulu.
// - Menampilkan sumber Quiz.
// - Menampilkan topik Phrasebook.
// - Menampilkan tanggal dan waktu.
// - Menampilkan skor aktual.
// - Menampilkan benar dan salah.
// - Membuka kembali S11 Quiz Result.
// - Mendukung refresh.
// - Sinkronisasi otomatis.
// - Mendukung Light Mode dan Dark Mode.
//
// Membuka riwayat tidak menyimpan hasil ulang.
// Tidak menambah streak atau target harian.
// ===============================================

class _QuizHistoryPage extends StatefulWidget {
  const _QuizHistoryPage();

  @override
  State<_QuizHistoryPage> createState() => _QuizHistoryPageState();
}

class _QuizHistoryPageState extends State<_QuizHistoryPage>
    with WidgetsBindingObserver {
  // ===========================================
  // TEMA
  // ===========================================

  AppThemeColors get colors => context.appColors;

  // ===========================================
  // DATA RIWAYAT QUIZ
  // ===========================================

  late Future<List<QuizHistoryItem>> _historyFuture;

  bool _openingResult = false;

  // ===========================================
  // INIT STATE
  // ===========================================

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _historyFuture = QuizHistoryStore.load();

    QuizHistoryStore.changes.addListener(_onHistoryChanged);
  }

  // ===========================================
  // REFRESH SAAT APLIKASI AKTIF KEMBALI
  // ===========================================

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_reload());
    }
  }

  // ===========================================
  // LISTENER RIWAYAT
  // ===========================================

  void _onHistoryChanged() {
    if (!mounted) return;

    unawaited(_reload());
  }

  // ===========================================
  // DISPOSE
  // ===========================================

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    QuizHistoryStore.changes.removeListener(_onHistoryChanged);

    super.dispose();
  }

  // ===========================================
  // MEMUAT ULANG RIWAYAT
  //
  // FutureBuilder hanya menggunakan
  // future terbaru.
  //
  // Kesalahan ditampilkan pada UI.
  // ===========================================

  Future<void> _reload() async {
    if (!mounted) return;

    final future = QuizHistoryStore.load();

    setState(() {
      _historyFuture = future;
    });

    try {
      await future;
    } catch (error) {
      debugPrint('Gagal memuat riwayat Quiz: $error');

      // FutureBuilder menangani error state.
    }
  }

  // ===========================================
  // PESAN
  // ===========================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ===========================================
  // MEMBUKA HASIL QUIZ DARI RIWAYAT
  //
  // Menggunakan ID sesi yang telah tersimpan.
  //
  // Data diambil kembali melalui service
  // agar tidak membuka data yang sudah dihapus.
  //
  // S11 hanya menampilkan hasil.
  // Tidak memanggil saveResult().
  // ===========================================

  Future<void> _openResult(QuizHistoryItem item) async {
    if (!mounted ||
        _openingResult ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }

    setState(() {
      _openingResult = true;
    });

    try {
      final current = await QuizHistoryStore.getById(item.id);

      if (!mounted) return;

      if (current == null) {
        _showMessage('Riwayat Quiz sudah tidak tersedia.');

        await _reload();

        return;
      }

      if (!current.isValid) {
        _showMessage('Data hasil Quiz tidak valid.');

        return;
      }

      if (ModalRoute.of(context)?.isCurrent == false) {
        return;
      }

      // =====================================
      // DETAIL JAWABAN S11
      // =====================================

      final answers = List<QuizResultAnswer>.unmodifiable(
        current.answers.map(
          (answer) => QuizResultAnswer(
            word: answer.word,
            selectedAnswer: answer.selectedAnswer,
            correctAnswer: answer.correctAnswer,
            isCorrect: answer.isCorrect,
          ),
        ),
      );

      // =====================================
      // METADATA SESI S11
      //
      // Menggunakan waktu asli.
      // Tidak membuat waktu penyelesaian baru.
      // =====================================

      final session = QuizResultSession(
        id: current.id,
        source: current.source.name,
        topicId: current.topicId,
        topicName: current.topicName,
        completedAt: current.completedAt,
      );

      // =====================================
      // BUKA HALAMAN HASIL
      // =====================================

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => S11QuizResult(
            score: current.correctAnswers,
            total: current.totalQuestions,
            wrongWords: current.wrongWords,
            session: session,
            answerDetails: answers,
          ),
        ),
      );

      if (mounted) {
        await _reload();
      }
    } catch (error) {
      debugPrint('Gagal membuka hasil Quiz: $error');

      _showMessage('Hasil Quiz belum dapat dibuka.');
    } finally {
      if (mounted) {
        setState(() {
          _openingResult = false;
        });
      }
    }
  }

  // ===========================================
  // KEMBALI
  // ===========================================

  void _goBack() {
    if (!mounted || _openingResult) {
      return;
    }

    Navigator.of(context).maybePop();
  }

  // ===========================================
  // HEADER RIWAYAT QUIZ
  // ===========================================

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
            onTap: _openingResult ? null : _goBack,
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
                'Riwayat Quiz',
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.9,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                'Pantau hasil latihanmu.',
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),

        IconButton(
          tooltip: 'Muat ulang',
          onPressed: _openingResult
              ? null
              : () {
                  unawaited(_reload());
                },
          icon: Icon(Icons.refresh_rounded, color: colors.primary, size: 25),
        ),
      ],
    );
  }

  // ===========================================
  // WARNA SKOR
  //
  // Hijau: 80% atau lebih.
  // Oranye: 60% sampai 79%.
  // Merah: kurang dari 60%.
  //
  // Mengikuti status warna tema LastSeen.
  // ===========================================

  Color _scoreColor(QuizHistoryItem item) {
    if (item.percentage >= 80) {
      return colors.success;
    }

    if (item.percentage >= 60) {
      return colors.warning;
    }

    return colors.error;
  }

  Color _scoreBackground(QuizHistoryItem item) {
    if (item.percentage >= 80) {
      return colors.successBackground;
    }

    if (item.percentage >= 60) {
      return colors.warningBackground;
    }

    return colors.errorBackground;
  }

  // ===========================================
  // KARTU RIWAYAT QUIZ
  //
  // Seluruh informasi berasal dari
  // QuizHistoryItem yang tersimpan.
  // ===========================================

  Widget _buildHistoryCard(QuizHistoryItem item) {
    final scoreColor = _scoreColor(item);

    final scoreBackground = _scoreBackground(item);

    final isPhrasebook = item.source == QuizHistorySource.phrasebook;

    final topicName = item.topicName?.trim();

    final showTopic = isPhrasebook && topicName != null && topicName.isNotEmpty;

    return Semantics(
      button: true,
      enabled: !_openingResult,
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: _openingResult
              ? null
              : () {
                  unawaited(_openResult(item));
                },
          borderRadius: BorderRadius.circular(24),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // =================================
                // SUMBER DAN SKOR
                // =================================

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 47,
                      height: 47,
                      decoration: BoxDecoration(
                        color: isPhrasebook
                            ? colors.infoBackground
                            : colors.selected,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        isPhrasebook
                            ? Icons.forum_outlined
                            : Icons.menu_book_rounded,
                        color: isPhrasebook ? colors.secondary : colors.primary,
                        size: 25,
                      ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.sourceLabel,
                            style: TextStyle(
                              color: colors.ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),

                          if (showTopic) ...[
                            const SizedBox(height: 4),

                            Text(
                              topicName,
                              style: TextStyle(
                                color: colors.muted,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ],

                          const SizedBox(height: 5),

                          Text(
                            item.formattedDateTime,
                            style: TextStyle(
                              color: colors.muted,
                              fontSize: 11,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 8),

                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: scoreBackground,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Text(
                        '${item.percentage}%',
                        style: TextStyle(
                          color: scoreColor,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // =================================
                // PROGRESS SKOR
                // =================================
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: item.progress,
                    minHeight: 7,
                    backgroundColor: colors.border,
                    color: scoreColor,
                    semanticsLabel: 'Skor Quiz',
                    semanticsValue: '${item.percentage} persen',
                  ),
                ),

                const SizedBox(height: 13),

                // =================================
                // STATISTIK SESI
                // =================================
                Wrap(
                  spacing: 14,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${item.totalQuestions} soal',
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          color: colors.success,
                          size: 16,
                        ),

                        const SizedBox(width: 4),

                        Text(
                          '${item.correctAnswers} benar',
                          style: TextStyle(
                            color: colors.success,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),

                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cancel_rounded,
                          color: colors.error,
                          size: 16,
                        ),

                        const SizedBox(width: 4),

                        Text(
                          '${item.wrongAnswers} salah',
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

                const SizedBox(height: 12),

                Divider(color: colors.border, height: 1),

                const SizedBox(height: 10),

                // =================================
                // LIHAT DETAIL HASIL
                // =================================
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Lihat detail hasil',
                        style: TextStyle(
                          color: colors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),

                    Icon(
                      Icons.chevron_right_rounded,
                      color: colors.primary,
                      size: 21,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================
  // EMPTY STATE
  //
  // Ditampilkan jika pengguna belum
  // memiliki riwayat Quiz.
  //
  // Tidak menggunakan contoh hasil dummy.
  // ===========================================

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 95,
              height: 95,
              decoration: BoxDecoration(
                color: colors.selected,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.history_rounded,
                color: colors.primary,
                size: 48,
              ),
            ),

            const SizedBox(height: 22),

            Text(
              'Belum ada riwayat Quiz',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.ink,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),

            const SizedBox(height: 10),

            Text(
              'Selesaikan Quiz pertamamu '
              'untuk melihat hasil latihan '
              'dan perkembangan skormu di sini.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.6),
            ),

            const SizedBox(height: 24),

            SizedBox(
              width: double.infinity,
              height: 51,
              child: ElevatedButton(
                onPressed: _goBack,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(27),
                  ),
                ),
                child: const Text(
                  'Kembali ke Learn',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================
  // ERROR STATE
  //
  // Kesalahan membaca penyimpanan
  // tidak dianggap sebagai riwayat kosong.
  //
  // Tidak menghapus data secara otomatis.
  // ===========================================

  Widget _buildErrorState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: colors.errorBackground,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                color: colors.error,
                size: 45,
              ),
            ),

            const SizedBox(height: 22),

            Text(
              'Riwayat gagal dimuat',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.ink,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 10),

            Text(
              'Riwayat Quiz belum dapat dibaca. '
              'Silakan coba muat ulang.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.5),
            ),

            const SizedBox(height: 24),

            SizedBox(
              width: double.infinity,
              height: 51,
              child: ElevatedButton(
                onPressed: () {
                  unawaited(_reload());
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(27),
                  ),
                ),
                child: const Text(
                  'Coba muat ulang',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================
  // DAFTAR RIWAYAT
  //
  // Data sudah diurutkan dari terbaru
  // melalui QuizHistoryStore.load().
  //
  // ListView.builder digunakan agar
  // daftar tidak dibangun sekaligus.
  // ===========================================

  Widget _buildHistoryList(List<QuizHistoryItem> items) {
    return RefreshIndicator(
      onRefresh: _reload,
      color: colors.primary,
      backgroundColor: colors.surface,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 25),
        itemCount: items.length + 1,
        itemBuilder: (context, index) {
          // =================================
          // JUMLAH SESI YANG TERSIMPAN
          // =================================

          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${items.length} sesi Quiz',
                      style: TextStyle(
                        color: colors.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),

                  Text(
                    'Terbaru',
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            );
          }

          final item = items[index - 1];

          return Padding(
            key: ValueKey(item.id),
            padding: const EdgeInsets.only(bottom: 12),
            child: _buildHistoryCard(item),
          );
        },
      ),
    );
  }

  // ===========================================
  // KONTEN RIWAYAT QUIZ
  // ===========================================

  Widget _buildContent() {
    return FutureBuilder<List<QuizHistoryItem>>(
      future: _historyFuture,
      builder: (context, snapshot) {
        // =====================================
        // LOADING PERTAMA
        // =====================================

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return Center(
            child: CircularProgressIndicator(color: colors.primary),
          );
        }

        // =====================================
        // ERROR
        // =====================================

        if (snapshot.connectionState == ConnectionState.done &&
            snapshot.hasError) {
          return _buildErrorState();
        }

        final items = snapshot.data;

        if (items == null) {
          return _buildErrorState();
        }

        // =====================================
        // EMPTY STATE
        // =====================================

        if (items.isEmpty) {
          return _buildEmptyState();
        }

        // =====================================
        // RIWAYAT AKTUAL
        // =====================================

        return Column(
          children: [
            if (snapshot.connectionState == ConnectionState.waiting)
              LinearProgressIndicator(
                minHeight: 2,
                color: colors.primary,
                backgroundColor: colors.selected,
              ),

            Expanded(child: _buildHistoryList(items)),
          ],
        );
      },
    );
  }

  // ===========================================
  // HALAMAN UTAMA RIWAYAT QUIZ
  //
  // Tidak menambahkan bottom navigation baru.
  //
  // Pengguna dapat kembali melalui tombol
  // Back atau tombol kembali di header.
  // ===========================================

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: !_openingResult,
      child: Scaffold(
        backgroundColor: colors.background,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                child: _buildHeader(),
              ),

              const SizedBox(height: 18),

              if (_openingResult)
                LinearProgressIndicator(
                  minHeight: 2,
                  color: colors.primary,
                  backgroundColor: colors.selected,
                ),

              Expanded(child: _buildContent()),
            ],
          ),
        ),
      ),
    );
  }
}
