import 'dart:async';

import 'package:flutter/material.dart';

import '../nav.dart';
import '../services/learning_store.dart';
import '../theme/theme_extensions.dart';

import 's09_quiz_setup.dart';
import 's12_vocabulary_review.dart';

// ===============================================
// LASTSEEN - SMART LEARNING
// Target dipilih satu kali oleh pengguna.
// Mendukung sistem tema terpusat.
//
// UPDATE:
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
// Seluruh data menggunakan LearningStore.
// Tidak menggunakan data dummy.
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
  // Data asli dari LearningStore.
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
      await showModalBottomSheet<void>(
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
                    Text(
                      'Learning Progress',
                      style: TextStyle(
                        color: sheetColors.ink,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 18),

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
                  ],
                ),
              ),
            ),
          );
        },
      );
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
