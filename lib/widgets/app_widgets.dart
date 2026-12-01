import 'package:flutter/material.dart';

import '../theme/theme_extensions.dart';

// ==========================================
// LASTSEEN - SHARED APPLICATION WIDGETS
// ==========================================
// Menggunakan sistem tema terpusat.
// Mendukung Light Mode dan Dark Mode.
// ==========================================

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

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Row(
      children: [
        if (showBack) ...[
          GestureDetector(
            onTap: onBack ?? () => Navigator.pop(context),
            child: Container(
              width: 35,
              height: 31,
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border.all(
                  color: colors.border,
                ),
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
          const SizedBox(width: 8),
        ],
        Text(
          label,
          style: TextStyle(
            color: colors.muted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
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
        border: Border.all(
          color: colors.border,
        ),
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
          Text(
            body,
            style: TextStyle(
              color: colors.muted,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return card;

    return GestureDetector(
      onTap: onTap,
      child: card,
    );
  }
}

// ==========================================
// STATUS CARD
// ==========================================

class StatusCard extends StatelessWidget {
  const StatusCard({
    super.key,
    required this.text,
    required this.bg,
    required this.fg,
  });

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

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

    return Container(
      width: double.infinity,
      height: 48,
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Text(
            text,
            style: TextStyle(
              color: foregroundColor,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          Text(
            'Loading / Preview',
            style: TextStyle(
              color: secondaryTextColor,
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// STATE KIND
// ==========================================

enum StateKind {
  loading,
  error,
  success,
  info,
}

// ==========================================
// STATE BANNER
// ==========================================
// Feedback kondisi loading, error,
// success, dan informasi.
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
      StateKind.loading => (
          colors.loadingBackground,
          colors.loading,
        ),
      StateKind.error => (
          colors.errorBackground,
          colors.error,
        ),
      StateKind.success => (
          colors.successBackground,
          colors.success,
        ),
      StateKind.info => (
          colors.infoBackground,
          colors.info,
        ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          // ==================================
          // LOADING INDICATOR
          // ==================================

          if (kind == StateKind.loading) ...[
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: fg,
              ),
            ),
            const SizedBox(width: 10),
          ],

          // ==================================
          // STATUS MESSAGE
          // ==================================

          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),

          // ==================================
          // ACTION BUTTON
          // ==================================

          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Text(
                action!,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.underline,
                  decorationColor: fg,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ==========================================
// SECTION LABEL
// ==========================================

class SectionLabel extends StatelessWidget {
  const SectionLabel(
    this.text, {
    super.key,
  });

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
