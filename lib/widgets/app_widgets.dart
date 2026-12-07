import 'package:flutter/material.dart';

import '../theme/theme_extensions.dart';


// ==========================================
// SCREEN HEADER
// ==========================================

class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.label,
    this.showBack = true,
    this.onBack,
  });

  final String label;
  final bool showBack;
  final VoidCallback? onBack;

  // ==========================================
  // PENANGANAN NAVIGASI BACK
  // ==========================================

  void _handleBack(BuildContext context) {
    if (!context.mounted) return;

    // Jangan menjalankan navigasi apabila
    // halaman sudah tidak aktif.

    final route = ModalRoute.of(context);

    if (route != null && !route.isCurrent) {
      return;
    }

    // Gunakan callback khusus apabila tersedia.

    final callback = onBack;

    if (callback != null) {
      callback();
      return;
    }

    // Menghormati mekanisme pencegahan
    // keluar halaman seperti PopScope.

    Navigator.maybeOf(context)?.maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Row(
      children: [
        if (showBack) ...[
          // ==================================
          // TOMBOL BACK
          // ==================================

          Semantics(
            button: true,
            label: MaterialLocalizations.of(context).backButtonTooltip,
            onTap: () => _handleBack(context),
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _handleBack(context),
              child: Container(
                width: 35,
                height: 31,
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    '‹',
                    style: TextStyle(
                      color: colors.ink,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),
        ],

        // ====================================
        // LABEL HEADER
        //
        // Flexible mencegah teks panjang
        // menyebabkan overflow pada Row.
        // ====================================
        Flexible(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ],
    );
  }
}

// ==========================================
// INFO CARD
// ==========================================

class InfoCard extends StatelessWidget {
  const InfoCard({
    super.key,
    required this.title,
    required this.body,
    this.onTap,
  });

  final String title;
  final String body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: colors.ink,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),

          const SizedBox(height: 8),

          Text(body, style: TextStyle(color: colors.muted, fontSize: 12)),
        ],
      ),
    );

    // InfoCard biasa tidak memerlukan
    // interaksi apabila callback tidak tersedia.

    if (onTap == null) return card;

    return GestureDetector(onTap: onTap, child: card);
  }
}

// ==========================================
// STATUS CARD
// ==========================================
//
// Menampilkan informasi status aktual.
//
// secondaryText bersifat opsional.
// Tidak lagi menampilkan tulisan permanen
// "Loading / Preview".
//
// Tinggi minimum tetap 48, tetapi dapat
// bertambah apabila teks membutuhkan ruang.
//
// ==========================================

class StatusCard extends StatelessWidget {
  const StatusCard({
    super.key,
    required this.text,
    required this.bg,
    required this.fg,
    this.secondaryText,
  });

  final String text;
  final Color bg;
  final Color fg;

  // Informasi tambahan yang dapat ditentukan
  // berdasarkan kondisi sebenarnya.

  final String? secondaryText;

  @override
  Widget build(BuildContext context) {
    // Mempertahankan warna status yang dikirim
    // oleh halaman pemanggil.

    final backgroundColor = bg;
    final foregroundColor = fg;

    // Menyesuaikan warna teks tambahan
    // agar tetap terbaca pada background status.

    final secondaryTextColor =
        ThemeData.estimateBrightnessForColor(backgroundColor) == Brightness.dark
        ? AppThemeColors.dark.ink
        : AppThemeColors.light.ink;

    final description = secondaryText?.trim();

    final hasSecondaryText = description != null && description.isNotEmpty;

    return Container(
      width: double.infinity,

      // ====================================
      // TINGGI RESPONSIF
      //
      // Tinggi normal tetap minimum 48.
      // Dapat bertambah untuk teks panjang.
      // ====================================
      constraints: const BoxConstraints(minHeight: 48),

      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),

      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ==================================
          // STATUS UTAMA
          // ==================================

          Expanded(
            flex: 3,
            child: Text(
              text,
              style: TextStyle(
                color: foregroundColor,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),

          // ==================================
          // INFORMASI TAMBAHAN
          //
          // Hanya ditampilkan apabila
          // informasi benar-benar tersedia.
          // ==================================
          if (hasSecondaryText) ...[
            const SizedBox(width: 8),

            Flexible(
              flex: 2,
              child: Text(
                description,
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: secondaryTextColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ==========================================
// STATE KIND
// ==========================================

enum StateKind { loading, error, success, info }

// ==========================================
// STATE BANNER
// ==========================================
//
// Feedback kondisi loading, error,
// success, dan informasi.
//
// Tombol aksi hanya ditampilkan apabila
// label dan callback tersedia.
//
// ==========================================

class StateBanner extends StatelessWidget {
  const StateBanner({
    super.key,
    required this.text,
    this.kind = StateKind.info,
    this.action,
    this.onAction,
  });

  final String text;
  final StateKind kind;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    // ======================================
    // WARNA STATUS DARI TEMA TERPUSAT
    // ======================================

    final (bg, fg) = switch (kind) {
      StateKind.loading => (colors.loadingBackground, colors.loading),
      StateKind.error => (colors.errorBackground, colors.error),
      StateKind.success => (colors.successBackground, colors.success),
      StateKind.info => (colors.infoBackground, colors.info),
    };

    // ======================================
    // VALIDASI ACTION
    //
    // Mencegah tombol terlihat aktif apabila
    // tidak memiliki fungsi yang dijalankan.
    // ======================================

    final actionLabel = action?.trim();

    final actionCallback = onAction;

    final hasAction =
        actionLabel != null && actionLabel.isNotEmpty && actionCallback != null;

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),

      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ==================================
          // LOADING INDICATOR
          // ==================================

          if (kind == StateKind.loading) ...[
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: fg),
            ),

            const SizedBox(width: 10),
          ],

          // ==================================
          // STATUS MESSAGE
          //
          // Live region membantu screen reader
          // mengetahui perubahan informasi.
          // ==================================
          Expanded(
            flex: 3,
            child: Semantics(
              liveRegion: true,
              child: Text(
                text,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),

          // ==================================
          // ACTION BUTTON
          //
          // Hanya tersedia jika label dan
          // callback sama-sama valid.
          // ==================================
          if (hasAction) ...[
            const SizedBox(width: 10),

            Flexible(
              flex: 2,
              child: Semantics(
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: actionCallback,
                  child: Text(
                    actionLabel,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: fg,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                      decorationColor: fg,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ==========================================
// SECTION LABEL
// ==========================================

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Text(
      text,
      style: TextStyle(
        color: colors.ink,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
