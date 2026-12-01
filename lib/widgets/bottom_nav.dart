import 'package:flutter/material.dart';

import '../nav.dart';
import '../theme/theme_extensions.dart';

// ==========================================
// BOTTOM NAVIGATION LASTSEEN
// ==========================================
// Menggunakan sistem tema terpusat.
// Mendukung Light Mode dan Dark Mode.
// ==========================================

class BottomNav extends StatelessWidget {
  const BottomNav({
    super.key,
    required this.currentIndex,
    required this.onChanged,
  });

  final int currentIndex;
  final ValueChanged<int> onChanged;

  // ==========================================
  // IKON NAVIGASI
  // ==========================================

  static const List<IconData> icons = [
    Icons.translate_rounded,
    Icons.document_scanner_outlined,
    Icons.school_outlined,
    Icons.menu_book_outlined,
    Icons.settings_outlined,
  ];

  static const List<String> labels = [
    'Translate',
    'Scan',
    'Learn',
    'Library',
    'Settings',
  ];

  @override
  Widget build(BuildContext context) {
    // ======================================
    // PENCEGAHAN NAVIGASI GANDA
    // ======================================
    //
    // Jika halaman berada di MainTabShell,
    // gunakan bottom navigation utama.
    // ======================================

    if (MainTabShell.isEmbedded(context)) {
      return const SizedBox.shrink();
    }

    // ======================================
    // SISTEM TEMA TERPUSAT
    // ======================================
    //
    // Seluruh warna diambil dari folder theme.
    // Otomatis mengikuti tema yang aktif.
    // ======================================

    final colors = context.appColors;

    final barBg = colors.surface;
    final barBorder = colors.border;

    final activeBg = colors.selected;
    final activeFg = colors.primary;
    final inactiveFg = colors.inactive;

    // ======================================
    // BOTTOM NAVIGATION UTAMA
    // ======================================

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: barBg,
        border: Border(
          top: BorderSide(
            color: barBorder,
            width: 1,
          ),
        ),
      ),

      // ======================================
      // SAFE AREA
      // ======================================
      //
      // Mencegah bottom navigation tertutup
      // navigation bar bawaan Android.
      //
      // Menyesuaikan jarak aman secara otomatis
      // pada perangkat Android maupun iOS.
      // ======================================

      child: SafeArea(
        top: false,
        bottom: true,
        left: true,
        right: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            8,
            8,
            8,
            8,
          ),
          child: Row(
            children: List.generate(
              labels.length,
              (index) {
                final bool isActive = currentIndex == index;

                return Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),

                    // ==========================
                    // PINDAH HALAMAN
                    // ==========================

                    onTap: () {
                      if (index != currentIndex) {
                        onChanged(index);
                      }
                    },

                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 3,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // ======================
                          // IKON + INDIKATOR AKTIF
                          // ======================

                          AnimatedContainer(
                            duration: const Duration(
                              milliseconds: 260,
                            ),
                            curve: Curves.easeInOutCubic,
                            width: isActive ? 56 : 48,
                            height: 35,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isActive ? activeBg : colors.transparent,
                              borderRadius: BorderRadius.circular(
                                22,
                              ),
                            ),
                            child: AnimatedScale(
                              scale: isActive ? 1.08 : 1.0,
                              duration: const Duration(
                                milliseconds: 260,
                              ),
                              curve: Curves.easeInOutCubic,
                              child: Icon(
                                icons[index],
                                size: 23,
                                color: isActive ? activeFg : inactiveFg,
                              ),
                            ),
                          ),

                          const SizedBox(height: 5),

                          // ======================
                          // LABEL MENU
                          // ======================

                          AnimatedDefaultTextStyle(
                            duration: const Duration(
                              milliseconds: 260,
                            ),
                            curve: Curves.easeInOutCubic,
                            style: TextStyle(
                              color: isActive ? activeFg : inactiveFg,
                              fontSize: 11,
                              fontWeight:
                                  isActive ? FontWeight.w700 : FontWeight.w500,
                            ),
                            child: Text(
                              labels[index],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
