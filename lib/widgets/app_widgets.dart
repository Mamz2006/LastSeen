import 'package:flutter/material.dart';

// ==========================================
// LASTSEEN - SHARED APP WIDGETS
// ==========================================
// - Mendukung Light Mode
// - Mendukung Dark Mode
// - Mengikuti tema global aplikasi
// - Mempertahankan desain sebelumnya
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final surfaceColor = isDark ? theme.colorScheme.surface : Colors.white;

    final borderColor =
        isDark ? theme.colorScheme.outline : const Color(0xFFE6EAF3);

    final textColor =
        isDark ? theme.colorScheme.onSurface : const Color(0xFF202640);

    final mutedColor =
        isDark ? theme.colorScheme.onSurfaceVariant : const Color(0xFF7B839B);

    return Row(
      children: [
        if (showBack) ...[
          GestureDetector(
            onTap: onBack ??
                () {
                  Navigator.maybePop(context);
                },
            child: Container(
              width: 35,
              height: 31,
              decoration: BoxDecoration(
                color: surfaceColor,
                border: Border.all(
                  color: borderColor,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(
                  '‹',
                  style: TextStyle(
                    color: textColor,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: mutedColor,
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final surfaceColor = isDark ? theme.colorScheme.surface : Colors.white;

    final borderColor =
        isDark ? theme.colorScheme.outline : const Color(0xFFE6EAF3);

    final textColor =
        isDark ? theme.colorScheme.onSurface : const Color(0xFF202640);

    final mutedColor =
        isDark ? theme.colorScheme.onSurfaceVariant : const Color(0xFF7B839B);

    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: surfaceColor,
        border: Border.all(
          color: borderColor,
        ),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: textColor,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: TextStyle(
              color: mutedColor,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) {
      return card;
    }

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

  // ======================================
  // MENYESUAIKAN WARNA STATUS
  // ======================================

  Color _darkBackground(Color color) {
    final hsl = HSLColor.fromColor(color);

    return hsl
        .withLightness(0.18)
        .withSaturation(
          hsl.saturation.clamp(0.0, 0.55).toDouble(),
        )
        .toColor();
  }

  Color _darkForeground(Color color) {
    final hsl = HSLColor.fromColor(color);

    return hsl
        .withLightness(0.78)
        .withSaturation(
          hsl.saturation.clamp(0.0, 0.85).toDouble(),
        )
        .toColor();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final backgroundColor = isDark ? _darkBackground(bg) : bg;

    final foregroundColor = isDark ? _darkForeground(fg) : fg;

    final secondaryTextColor =
        isDark ? theme.colorScheme.onSurface : const Color(0xFF202640);

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(
        minHeight: 48,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: foregroundColor,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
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

  // ======================================
  // WARNA LIGHT MODE
  // ======================================

  (Color, Color) _lightColors() {
    return switch (kind) {
      StateKind.loading => (
          const Color(0xFFE9EEFF),
          const Color(0xFF4365E8),
        ),
      StateKind.error => (
          const Color(0xFFFFF0F2),
          const Color(0xFFE45E73),
        ),
      StateKind.success => (
          const Color(0xFFE5F8F3),
          const Color(0xFF18A891),
        ),
      StateKind.info => (
          const Color(0xFFF1ECFF),
          const Color(0xFF7E66D9),
        ),
    };
  }

  // ======================================
  // WARNA DARK MODE
  // ======================================

  (Color, Color) _darkColors() {
    return switch (kind) {
      StateKind.loading => (
          const Color(0xFF242D52),
          const Color(0xFF93A7FF),
        ),
      StateKind.error => (
          const Color(0xFF3D2230),
          const Color(0xFFFF91A5),
        ),
      StateKind.success => (
          const Color(0xFF19382F),
          const Color(0xFF55DDB0),
        ),
      StateKind.info => (
          const Color(0xFF2D2548),
          const Color(0xFFB7A6FF),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final (bg, fg) = isDark ? _darkColors() : _lightColors();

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
                height: 1.4,
              ),
            ),
          ),

          // ==================================
          // ACTION BUTTON
          // ==================================

          if (action != null) ...[
            const SizedBox(width: 8),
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final textColor =
        isDark ? theme.colorScheme.onSurface : const Color(0xFF1F2540);

    return Text(
      text,
      style: TextStyle(
        color: textColor,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
