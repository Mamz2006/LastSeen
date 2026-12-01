import 'package:flutter/material.dart';
import '../nav.dart';

// ==========================================
// BOTTOM NAVIGATION LASTSEEN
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
  // WARNA NAVIGASI
  // ==========================================

  static const Color primary = Color(0xFF4361EE);
  static const Color inactive = Color(0xFF9BA5BF);
  static const Color activeBackground = Color(0xFFE9EEFF);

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
    // LIGHT MODE & DARK MODE
    // ======================================

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final barBg = isDark ? const Color(0xFF161B2E) : Colors.white;

    final barBorder =
        isDark ? const Color(0xFF28304A) : const Color(0xFFE7EAF2);

    final activeBg = isDark ? const Color(0xFF242D52) : activeBackground;

    final activeFg = isDark ? const Color(0xFF7B93FF) : primary;

    final inactiveFg = isDark ? const Color(0xFF7D87A6) : inactive;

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
                              color: isActive ? activeBg : Colors.transparent,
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
