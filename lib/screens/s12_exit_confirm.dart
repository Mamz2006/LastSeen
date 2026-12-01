import 'package:flutter/material.dart';

import '../nav.dart';
import '../theme/theme_extensions.dart';
import '../widgets/app_widgets.dart';
import '../widgets/bottom_nav.dart';

// ==============================================
// LASTSEEN - EXIT CONFIRM
// ==============================================
// Konfirmasi keluar dari sesi Quiz.
// Mendukung Light Mode dan Dark Mode.
// ==============================================

class S12ExitConfirm extends StatelessWidget {
  const S12ExitConfirm({
    super.key,
    required this.onStay,
    required this.onExit,
  });

  final VoidCallback onStay;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    // ==========================================
    // SISTEM TEMA TERPUSAT
    // ==========================================

    final colors = context.appColors;

    final embedded = MainTabShell.isEmbedded(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  // ==================================
                  // HEADER
                  // ==================================

                  const ScreenHeader(
                    label: 'LASTSEEN   /   INTERACTIVE STATE',
                  ),

                  const SizedBox(height: 5),

                  Text(
                    'Keluar dari Quiz?',
                    style: TextStyle(
                      color: colors.ink,
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  const SizedBox(height: 12),

                  Text(
                    'Progres latihan saat ini akan dihentikan.',
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 12,
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ==================================
                  // KARTU KONFIRMASI
                  // ==================================

                  Container(
                    padding: const EdgeInsets.all(17),
                    decoration: BoxDecoration(
                      color: colors.infoBackground,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Konfirmasi keluar',
                          style: TextStyle(
                            color: colors.info,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Kamu masih memiliki pertanyaan yang belum selesai.',
                          style: TextStyle(
                            color: colors.ink,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ==================================
                  // TOMBOL TETAP LANJUT QUIZ
                  // ==================================

                  ElevatedButton(
                    onPressed: () {
                      onStay();
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.brandPrimary,
                      foregroundColor: colors.white,
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Tetap lanjut Quiz',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ==================================
                  // TOMBOL KELUAR KE LEARN
                  // ==================================

                  OutlinedButton(
                    onPressed: () {
                      onExit();
                      Navigator.pop(context);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.primary,
                      backgroundColor: colors.surface,
                      side: BorderSide(
                        color: colors.border,
                      ),
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Keluar ke Learn',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),

            // ======================================
            // BOTTOM NAVIGATION
            // ======================================
            // Hindari navigasi ganda apabila halaman
            // berada di dalam MainTabShell.
            // ======================================

            if (!embedded)
              BottomNav(
                currentIndex: 2,
                onChanged: (index) {
                  openTab(context, index);
                },
              ),
          ],
        ),
      ),
    );
  }
}
