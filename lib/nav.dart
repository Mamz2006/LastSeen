import 'package:flutter/material.dart';

import 'screens/s02_translate_home.dart';
import 'screens/s04_smart_scan.dart';
import 'screens/s08_learn_dashboard.dart';
import 'screens/s13_vocabulary.dart';
import 'screens/s14_settings.dart';

import 'widgets/bottom_nav.dart';
import 'theme/theme_extensions.dart';

// ==========================================
// LASTSEEN - CENTRALIZED NAVIGATION
// ==========================================
//
// PENYEMPURNAAN:
// - Validasi BuildContext sebelum navigasi.
// - Pencegahan navigasi dari route nonaktif.
// - Antrean tab mengikuti pilihan terakhir.
// - TickerMode hanya aktif pada tab terpilih.
// - Halaman nonaktif tidak menerima sentuhan.
// - Fokus halaman lama dilepaskan.
// - State setiap halaman tetap dipertahankan.
// - Animasi slide 260 ms tetap dipertahankan.
// - Bottom Navigation tetap diam.
//
// Tidak mengubah desain UI.
// Tidak menggunakan dependency tambahan.
// ==========================================

// ==========================================
// VALIDASI CONTEXT NAVIGASI
// ==========================================

bool _canNavigate(BuildContext context) {
  if (!context.mounted) {
    return false;
  }

  final route = ModalRoute.of(context);

  if (route != null && !route.isCurrent) {
    return false;
  }

  return Navigator.maybeOf(context) != null;
}

// ==========================================
// NAVIGASI KE HALAMAN DETAIL
// ==========================================

void pushScreen(BuildContext context, Widget screen) {
  if (!_canNavigate(context)) {
    return;
  }

  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
}

// ==========================================
// MENGGANTI HALAMAN
// ==========================================

void replaceScreen(BuildContext context, Widget screen) {
  if (!_canNavigate(context)) {
    return;
  }

  Navigator.of(context)
      .pushReplacement(MaterialPageRoute<void>(builder: (_) => screen));
}

// ==========================================
// NAVIGASI ANTAR TAB
// ==========================================

void openTab(BuildContext context, int index) {
  if (!_canNavigate(context)) {
    return;
  }

  final targetIndex = index.clamp(0, 4).toInt();

  final shell = context.findAncestorStateOfType<MainTabShellState>();

  // ========================================
  // JIKA SUDAH ADA DI HALAMAN UTAMA
  //
  // Gunakan MainTabShell yang sudah ada.
  // Tidak membuat instance halaman utama baru.
  // ========================================

  if (shell != null && shell.mounted) {
    shell.goToTab(targetIndex);
    return;
  }

  // ========================================
  // JIKA DIPANGGIL DARI HALAMAN LAIN
  //
  // Perilaku navigasi asli dipertahankan.
  // Kembali ke MainTabShell dan membersihkan
  // route sebelumnya.
  // ========================================

  FocusManager.instance.primaryFocus?.unfocus();

  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute<void>(
      builder: (_) => MainTabShell(initialIndex: targetIndex),
    ),
    (route) => false,
  );
}

// ==========================================
// MAIN TAB SHELL
// ==========================================

class MainTabShell extends StatefulWidget {
  const MainTabShell({super.key, this.initialIndex = 0})
    : assert(initialIndex >= 0 && initialIndex <= 4);

  final int initialIndex;

  // ========================================
  // MEMERIKSA APAKAH HALAMAN
  // BERADA DALAM MAIN TAB SHELL
  // ========================================

  static bool isEmbedded(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_TabShellScope>() != null;
  }

  @override
  State<MainTabShell> createState() => MainTabShellState();
}

// ==========================================
// STATE NAVIGASI UTAMA
// ==========================================

class MainTabShellState extends State<MainTabShell>
    with SingleTickerProviderStateMixin {
  // ======================================
  // DURASI ANIMASI
  // ======================================

  static const Duration transitionDuration = Duration(milliseconds: 260);

  // ======================================
  // CONTROLLER
  // ======================================

  late final AnimationController _controller;

  late final CurvedAnimation _animation;

  // ======================================
  // HALAMAN UTAMA
  //
  // Dibuat satu kali agar state halaman
  // tidak direset setiap pergantian tab.
  // ======================================

  late final List<Widget> _pages;

  // ======================================
  // STATE NAVIGASI
  // ======================================

  late int _selectedIndex;

  late int _previousIndex;

  // Menyimpan pilihan tab terakhir ketika
  // animasi perpindahan masih berlangsung.

  int? _queuedIndex;

  // Mencegah callback antrean lama berjalan
  // setelah terdapat permintaan navigasi baru.

  int _navigationGeneration = 0;

  // ======================================
  // INISIALISASI
  // ======================================

  @override
  void initState() {
    super.initState();

    _selectedIndex = widget.initialIndex.clamp(0, 4).toInt();

    _previousIndex = _selectedIndex;

    // ====================================
    // HALAMAN UTAMA
    //
    // Urutan tab harus sesuai BottomNav:
    //
    // 0 - Translate
    // 1 - Scan
    // 2 - Learn
    // 3 - Library
    // 4 - Settings
    // ====================================

    _pages = const [
      S02TranslateHome(),
      S04SmartScan(),
      S08LearnDashboard(),
      S13Vocabulary(),
      S14Settings(),
    ];

    // ====================================
    // ANIMATION CONTROLLER
    // ====================================

    _controller = AnimationController(
      vsync: this,
      duration: transitionDuration,
      value: 1.0,
    );

    // ====================================
    // ANIMASI SMOOTH
    // ====================================

    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );

    // ====================================
    // MENDENGARKAN STATUS ANIMASI
    // ====================================

    _controller.addStatusListener(_onAnimationStatus);
  }

  // ======================================
  // PINDAH TAB
  //
  // Antrean menggunakan pilihan terakhir
  // pengguna, bukan pilihan sebelumnya.
  // ======================================

  void goToTab(int index) {
    if (!mounted) {
      return;
    }

    if (index < 0 || index >= _pages.length) {
      return;
    }

    // ====================================
    // PASTIKAN MAIN TAB SHELL MASIH AKTIF
    // ====================================

    final route = ModalRoute.of(context);

    if (route != null && !route.isCurrent) {
      return;
    }

    // Setiap permintaan navigasi yang valid
    // membatalkan callback antrean sebelumnya.

    _navigationGeneration++;

    // ====================================
    // JIKA MASIH ANIMASI
    //
    // Jika pengguna memilih tab aktif,
    // batalkan perpindahan yang mengantre.
    //
    // Jika memilih tab lain, simpan hanya
    // pilihan yang paling terakhir.
    // ====================================

    if (_controller.isAnimating) {
      _queuedIndex = index == _selectedIndex ? null : index;

      return;
    }

    // ====================================
    // BERSIHKAN ANTREAN LAMA
    // ====================================

    _queuedIndex = null;

    // ====================================
    // JANGAN ANIMASIKAN TAB YANG SAMA
    // ====================================

    if (index == _selectedIndex) {
      return;
    }

    // ====================================
    // LEPASKAN FOKUS HALAMAN SEBELUMNYA
    //
    // Mencegah keyboard tetap terbuka
    // ketika pengguna berpindah tab.
    // ====================================

    FocusManager.instance.primaryFocus?.unfocus();

    // ====================================
    // PERBARUI TAB AKTIF
    // ====================================

    setState(() {
      _previousIndex = _selectedIndex;

      _selectedIndex = index;
    });

    // ====================================
    // MULAI TRANSISI DARI AWAL
    // ====================================

    _controller.forward(from: 0);
  }

  // ======================================
  // SETELAH ANIMASI SELESAI
  //
  // Jalankan perpindahan berikutnya hanya
  // jika permintaan tersebut masih berlaku.
  // ======================================

  void _onAnimationStatus(AnimationStatus status) {
    if (!mounted || status != AnimationStatus.completed) {
      return;
    }

    // ====================================
    // SELESAIKAN TRANSISI HALAMAN
    // ====================================

    if (_previousIndex != _selectedIndex) {
      setState(() {
        _previousIndex = _selectedIndex;
      });
    }

    // ====================================
    // AMBIL PILIHAN TAB TERAKHIR
    // ====================================

    final nextIndex = _queuedIndex;

    final generation = _navigationGeneration;

    _queuedIndex = null;

    if (nextIndex == null || nextIndex == _selectedIndex) {
      return;
    }

    // ====================================
    // JALANKAN SETELAH FRAME SELESAI
    //
    // Hindari menjalankan callback antrean
    // yang sudah tidak sesuai dengan
    // pilihan terakhir pengguna.
    // ====================================

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      if (generation != _navigationGeneration) {
        return;
      }

      if (_controller.isAnimating) {
        return;
      }

      goToTab(nextIndex);
    });
  }

  // ======================================
  // MENGHITUNG ARAH SLIDE
  // ======================================

  double _getPageOffset(int pageIndex, double progress, double width) {
    // ====================================
    // TIDAK ADA PERPINDAHAN
    // ====================================

    if (_previousIndex == _selectedIndex) {
      return 0;
    }

    // ====================================
    // MENU KE KANAN:
    // KONTEN BERGESER KE KIRI
    //
    // MENU KE KIRI:
    // KONTEN BERGESER KE KANAN
    // ====================================

    final direction = _selectedIndex > _previousIndex ? 1.0 : -1.0;

    // ====================================
    // HALAMAN LAMA KELUAR
    // ====================================

    if (pageIndex == _previousIndex) {
      return -direction * progress * width;
    }

    // ====================================
    // HALAMAN BARU MASUK
    // ====================================

    if (pageIndex == _selectedIndex) {
      return direction * (1 - progress) * width;
    }

    return 0;
  }

  // ======================================
  // MEMBANGUN ANIMASI HALAMAN
  //
  // VISIBILITY:
  // Halaman lama dan baru tetap terlihat
  // selama transisi berlangsung.
  //
  // ACTIVITY:
  // Hanya halaman terpilih yang aktif.
  //
  // INTERACTION:
  // Halaman nonaktif tidak dapat menerima
  // sentuhan maupun fokus.
  // ======================================

  Widget _buildAnimatedContent() {
    return LayoutBuilder(
      builder: (context, constraints) {
        return ClipRect(
          child: AnimatedBuilder(
            animation: _animation,
            builder: (context, child) {
              return Stack(
                fit: StackFit.expand,

                children: List.generate(_pages.length, (index) {
                  // ====================
                  // STATUS TAB AKTIF
                  // ====================

                  final active = index == _selectedIndex;

                  // ====================
                  // STATUS VISUAL
                  //
                  // Halaman lama tetap
                  // terlihat selama
                  // proses animasi.
                  // ====================

                  final visible = active || index == _previousIndex;

                  // ====================
                  // POSISI ANIMASI
                  // ====================

                  final offset = _getPageOffset(
                    index,
                    _animation.value,
                    constraints.maxWidth,
                  );

                  return Offstage(
                    offstage: !visible,

                    // ==================
                    // LIFECYCLE TAB
                    //
                    // Screen yang memakai
                    // TickerMode dapat
                    // mendeteksi perubahan
                    // status tab aktif.
                    // ==================
                    child: TickerMode(
                      enabled: active,

                      // ================
                      // PENGAMAN SENTUHAN
                      //
                      // Halaman lama tidak
                      // dapat ditekan saat
                      // sedang bergeser.
                      // ================
                      child: IgnorePointer(
                        ignoring: !active,

                        // ==============
                        // PENGAMAN FOKUS
                        //
                        // Halaman nonaktif
                        // tidak menerima
                        // fokus keyboard.
                        // ==============
                        child: ExcludeFocus(
                          excluding: !active,

                          // ============
                          // AKSESIBILITAS
                          //
                          // Halaman lama
                          // tidak dibaca
                          // screen reader
                          // selama transisi.
                          // ============
                          child: ExcludeSemantics(
                            excluding: !active,

                            // ==========
                            // ANIMASI SLIDE
                            // ==========
                            child: Transform.translate(
                              offset: Offset(offset, 0),

                              child: _pages[index],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              );
            },
          ),
        );
      },
    );
  }

  // ======================================
  // TAMPILAN UTAMA
  // ======================================

  @override
  Widget build(BuildContext context) {
    // ====================================
    // MENGAMBIL WARNA DARI TEMA TERPUSAT
    // ====================================

    final colors = context.appColors;

    return Scaffold(
      backgroundColor: colors.background,

      // ==================================
      // HANYA KONTEN YANG BERGERAK
      // ==================================
      body: _TabShellScope(child: _buildAnimatedContent()),

      // ==================================
      // BOTTOM NAVIGATION TETAP DIAM
      //
      // SafeArea sudah tersedia di BottomNav.
      //
      // Bottom Navigation tetap menerima
      // pilihan pengguna selama animasi.
      // ==================================
      bottomNavigationBar: BottomNav(
        currentIndex: _selectedIndex,
        onChanged: goToTab,
      ),
    );
  }

  // ======================================
  // MEMBERSIHKAN CONTROLLER
  // ======================================

  @override
  void dispose() {
    // Batalkan seluruh callback antrean
    // navigasi yang belum dijalankan.

    _navigationGeneration++;

    _queuedIndex = null;

    _controller.removeStatusListener(_onAnimationStatus);

    _animation.dispose();

    _controller.dispose();

    super.dispose();
  }
}

// ==========================================
// PENANDA MAIN TAB SHELL
//
// Digunakan oleh masing-masing screen
// untuk mengetahui apakah BottomNav
// sudah disediakan oleh MainTabShell.
//
// Mencegah Bottom Navigation tampil ganda.
// ==========================================

class _TabShellScope extends InheritedWidget {
  const _TabShellScope({required super.child});

  @override
  bool updateShouldNotify(covariant _TabShellScope oldWidget) {
    return false;
  }
}
