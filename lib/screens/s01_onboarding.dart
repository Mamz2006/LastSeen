import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../nav.dart';
import '../theme/theme_extensions.dart';

// ==========================================
// SPLASH SCREEN LASTSEEN
// ==========================================
// Menggunakan sistem tema terpusat.
// Mendukung Light Mode dan Dark Mode.
// Mempertahankan desain dan animasi asli.
// ==========================================

class S01Onboarding extends StatefulWidget {
  const S01Onboarding({super.key});

  @override
  State<S01Onboarding> createState() => _S01OnboardingState();
}

class _S01OnboardingState extends State<S01Onboarding>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  late final CurvedAnimation _fadeAnimation;
  late final CurvedAnimation _scaleCurve;
  late final CurvedAnimation _slideCurve;

  late final Animation<double> _scaleAnimation;
  late final Animation<Offset> _slideAnimation;

  Timer? _navigationTimer;

  // ======================================
  // INISIALISASI SPLASH SCREEN
  // ======================================

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );

    // Animasi muncul perlahan

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );

    // Animasi logo membesar secara halus

    _scaleCurve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
    );

    _scaleAnimation = Tween<double>(
      begin: 0.88,
      end: 1.0,
    ).animate(_scaleCurve);

    // Animasi konten bergerak ke atas

    _slideCurve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(_slideCurve);

    // Jalankan animasi

    _controller.forward();

    // Setelah 1,8 detik masuk halaman utama

    _navigationTimer = Timer(
      const Duration(milliseconds: 1800),
      _openMainPage,
    );
  }

  // ======================================
  // MEMBUKA NAVIGASI UTAMA LASTSEEN
  // ======================================

  void _openMainPage() {
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (context) => const MainTabShell(
          initialIndex: 0,
        ),
      ),
    );
  }

  // ======================================
  // TAMPILAN SPLASH SCREEN
  // ======================================

  @override
  Widget build(BuildContext context) {
    // ==================================
    // SISTEM TEMA TERPUSAT
    // ==================================

    final colors = context.appColors;
    final isDark = context.isDarkMode;

    // ==================================
    // STATUS BAR SYSTEM
    // ==================================

    final systemOverlayStyle = SystemUiOverlayStyle(
      statusBarColor: colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemOverlayStyle,
      child: Scaffold(
        backgroundColor: colors.splashTop,
        body: SizedBox.expand(
          child: Container(
            // ==========================
            // GRADIENT DARI TEMA TERPUSAT
            // ==========================

            decoration: BoxDecoration(
              gradient: colors.splashGradient,
            ),

            child: SafeArea(
              child: Stack(
                children: [
                  // =========================
                  // LOGO DAN NAMA APLIKASI
                  // =========================

                  Center(
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: SlideTransition(
                        position: _slideAnimation,
                        child: ScaleTransition(
                          scale: _scaleAnimation,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // ======================
                              // LOGO ASLI LASTSEEN
                              // ======================

                              Container(
                                width: 110,
                                height: 110,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(27),
                                  boxShadow: [
                                    BoxShadow(
                                      color: colors.primary.withValues(
                                        alpha: 0.18,
                                      ),
                                      blurRadius: 35,
                                      offset: const Offset(0, 14),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(27),
                                  child: Image.asset(
                                    'assets/Logo/logo.png',
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),

                              const SizedBox(height: 24),

                              // ======================
                              // NAMA APLIKASI
                              // ======================

                              Text(
                                'LastSeen',
                                style: TextStyle(
                                  color: colors.ink,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1.0,
                                ),
                              ),

                              const SizedBox(height: 9),

                              // ======================
                              // DESKRIPSI
                              // ======================

                              Text(
                                'Scan • Translate • Learn',
                                style: TextStyle(
                                  color: colors.muted,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // =========================
                  // LOADING DI BAWAH
                  // =========================

                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 45,
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 23,
                            height: 23,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                colors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Memuat...',
                            style: TextStyle(
                              color: colors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ======================================
  // MEMBERSIHKAN RESOURCE
  // ======================================

  @override
  void dispose() {
    _navigationTimer?.cancel();

    _fadeAnimation.dispose();
    _scaleCurve.dispose();
    _slideCurve.dispose();

    _controller.dispose();

    super.dispose();
  }
}
