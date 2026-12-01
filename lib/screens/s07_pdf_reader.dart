import 'package:flutter/material.dart';

import '../nav.dart';
import '../theme/theme_extensions.dart';
import '../widgets/app_widgets.dart';
import '../widgets/bottom_nav.dart';

import 's02_translate_home.dart';
import 's09_quiz_setup.dart';

// ==========================================
// LASTSEEN - PDF READER
// ==========================================
// Menggunakan sistem tema terpusat.
// Mendukung Light Mode dan Dark Mode.
// ==========================================

class S07PdfReader extends StatefulWidget {
  const S07PdfReader({super.key});

  @override
  State<S07PdfReader> createState() => _S07PdfReaderState();
}

class _S07PdfReaderState extends State<S07PdfReader> {
  // ========================================
  // SISTEM TEMA TERPUSAT
  // ========================================

  AppThemeColors get colors => context.appColors;

  // ========================================
  // STATE PDF
  // ========================================

  int _page = 1;
  bool _loadingPage = false;

  static const _totalPages = 5;

  // ========================================
  // PINDAH HALAMAN PDF
  // ========================================

  Future<void> _goToPage(int page) async {
    if (_loadingPage || page < 1 || page > _totalPages || page == _page) {
      return;
    }

    setState(() => _loadingPage = true);

    await Future<void>.delayed(
      const Duration(milliseconds: 500),
    );

    if (!mounted) return;

    setState(() {
      _loadingPage = false;
      _page = page;
    });
  }

  // ========================================
  // TAMPILAN UTAMA
  // ========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ==============================
                      // HEADER PDF READER
                      // ==============================

                      const ScreenHeader(
                        label: 'LASTSEEN   /   PDF READER',
                      ),

                      const SizedBox(height: 5),

                      Text(
                        'Pembaca PDF',
                        style: TextStyle(
                          color: colors.ink,
                          fontSize: 25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),

                      const SizedBox(height: 12),

                      Text(
                        'Pilih bagian teks yang ingin dipelajari.',
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 12,
                        ),
                      ),

                      const SizedBox(height: 12),

                      // ==============================
                      // INFORMASI DOKUMEN
                      // ==============================

                      const InfoCard(
                        title: 'Introduction_to_Languages.pdf',
                        body: 'PDF text • 5 halaman',
                      ),

                      const SizedBox(height: 12),

                      // ==============================
                      // KONTEN DOKUMEN PDF
                      // ==============================

                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          border: Border.all(
                            color: colors.border,
                          ),
                          borderRadius: BorderRadius.circular(17),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Introduction',
                              style: TextStyle(
                                color: colors.ink,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 9),
                            Text(
                              'Language learning is a continuous process. '
                              'Students improve through practice and feedback.\n\n'
                              'Reading helps learners build new vocabulary.',
                              style: TextStyle(
                                color: colors.ink,
                                fontSize: 13,
                                height: 1.38,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 12),

                      // ==============================
                      // PAGINATION
                      // ==============================

                      _buildPagination(),

                      // ==============================
                      // LOADING HALAMAN PDF
                      // ==============================

                      if (_loadingPage) ...[
                        const SizedBox(height: 12),
                        const StateBanner(
                          kind: StateKind.loading,
                          text: 'Memproses halaman PDF…',
                        ),
                      ],

                      const SizedBox(height: 12),

                      // ==============================
                      // TOMBOL TERJEMAHKAN
                      // ==============================

                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () => replaceScreen(
                            context,
                            const S02TranslateHome(),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.brandPrimary,
                            foregroundColor: colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            'Pilih Teks & Terjemahkan',
                            style: TextStyle(
                              color: colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      // ==============================
                      // TOMBOL QUIZ DOKUMEN
                      // ==============================

                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton(
                          onPressed: () => pushScreen(
                            context,
                            const S09QuizSetup(),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.primary,
                            side: BorderSide(
                              color: colors.border,
                            ),
                            backgroundColor: colors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Quiz dari Dokumen',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ==================================
            // BOTTOM NAVIGATION
            // ==================================
            // Sudah menggunakan tema terpusat
            // melalui bottom_nav.dart.
            // ==================================

            BottomNav(
              currentIndex: 1,
              onChanged: (i) => openTab(context, i),
            ),
          ],
        ),
      ),
    );
  }

  // ========================================
  // NAVIGASI HALAMAN PDF
  // ========================================

  Widget _buildPagination() {
    return Row(
      children: [
        // HALAMAN SEBELUMNYA

        Expanded(
          child: _pagePill(
            '‹',
            active: false,
            onTap: _page > 1 ? () => _goToPage(_page - 1) : null,
          ),
        ),

        const SizedBox(width: 8),

        // NOMOR HALAMAN

        Expanded(
          child: _pagePill(
            '$_page / $_totalPages',
            active: true,
          ),
        ),

        const SizedBox(width: 8),

        // HALAMAN BERIKUTNYA

        Expanded(
          child: _pagePill(
            '›',
            active: false,
            onTap: _page < _totalPages ? () => _goToPage(_page + 1) : null,
          ),
        ),
      ],
    );
  }

  // ========================================
  // KOMPONEN PAGINATION
  // ========================================

  Widget _pagePill(
    String label, {
    required bool active,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 37,
        decoration: BoxDecoration(
          color: active ? colors.selected : colors.surface,
          border: Border.all(
            color: active ? colors.primary : colors.border,
          ),
          borderRadius: BorderRadius.circular(19),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: active ? colors.primary : colors.muted,
              fontSize: 10,
              fontWeight: active ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
