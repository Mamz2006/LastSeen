import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../nav.dart';
import '../services/learning_store.dart';
import '../services/settings_store.dart';
import '../widgets/bottom_nav.dart';

// ==============================================
// LASTSEEN - PENGATURAN
//
// Fitur:
// - Paket Bahasa Offline untuk Terjemahan Tanpa Jaringan
// - Tema Tampilan (Terang / Gelap / Ikuti Sistem)
// - Bahasa Aplikasi (Indonesia / English)
// - Pengingat Belajar (Jadwal Jam & Hari)
// - Target Belajar, Kecepatan Suara TTS, & Data Lokal
// ==============================================

class S14Settings extends StatefulWidget {
  const S14Settings({super.key});

  @override
  State<S14Settings> createState() => _S14SettingsState();
}

class _S14SettingsState extends State<S14Settings> with WidgetsBindingObserver {
  // ==========================================
  // WARNA AKSEN LASTSEEN
  // ==========================================

  static const Color primary = Color(0xFF4664F2);
  static const Color purple = Color(0xFF704CF7);
  static const Color green = Color(0xFF15A879);
  static const Color orange = Color(0xFFEC8C00);
  static const Color cyan = Color(0xFF12A4B7);
  static const Color red = Color(0xFFE73752);

  static const String _libraryStorageKey = 'lastseen_vocabulary_v1';

  // ==========================================
  // CONTROLLER & STATE
  // ==========================================

  final FlutterTts _tts = FlutterTts();

  AppSettings _settings = const AppSettings();
  LearningSnapshot _snapshot = LearningSnapshot.empty();

  int _libraryCount = 0;
  bool _loading = true;
  bool _busy = false;
  bool _tabVisible = false;
  bool _speakingTest = false;

  final Map<String, double> _downloadingPacks = {};

  Timer? _reloadTimer;

  bool get _isEn => _settings.appLanguage == 'en';

  String _tr(String id, String en) => _isEn ? en : id;

  // ==========================================
  // PALET TEMA ADAPTIF (TERANG / GELAP)
  // ==========================================

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _bg => _isDark ? const Color(0xFF0F1322) : const Color(0xFFF5F7FD);
  Color get _surface => _isDark ? const Color(0xFF181D31) : Colors.white;
  Color get _surfaceSoft =>
      _isDark ? const Color(0xFF202740) : const Color(0xFFF7F8FF);
  Color get _ink => _isDark ? const Color(0xFFF1F4FF) : const Color(0xFF171C31);
  Color get _muted =>
      _isDark ? const Color(0xFF9BA5C4) : const Color(0xFF8791AC);
  Color get _border =>
      _isDark ? const Color(0xFF28304A) : const Color(0xFFE3E8F5);
  Color get _pillBg =>
      _isDark ? const Color(0xFF232B47) : const Color(0xFFF0F3FC);

  Color _badgeBg(Color lightColor, Color darkColor) =>
      _isDark ? darkColor : lightColor;

  // ==========================================
  // LIFECYCLE
  // ==========================================

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LearningStore.changes.addListener(_onStoreChanged);
    _reload();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final visible = TickerMode.valuesOf(context).enabled;
    if (visible != _tabVisible) {
      _tabVisible = visible;
      if (visible) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _reload();
        });
      } else {
        _stopTestAudio();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reload();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _stopTestAudio();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LearningStore.changes.removeListener(_onStoreChanged);
    _reloadTimer?.cancel();
    _tts.stop();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) return;
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 120), () {
      if (mounted) _reload();
    });
  }

  // ==========================================
  // MEMUAT DATA PENGATURAN & BELAJAR
  // ==========================================

  Future<void> _reload() async {
    try {
      final results = await Future.wait<Object>([
        SettingsStore.load(),
        LearningStore.load(),
        _readLibraryWordCount(),
      ]);

      if (!mounted) return;

      setState(() {
        _settings = results[0] as AppSettings;
        _snapshot = results[1] as LearningSnapshot;
        _libraryCount = results[2] as int;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
    }
  }

  Future<int> _readLibraryWordCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_libraryStorageKey);
      if (raw == null || raw.trim().isEmpty) return 0;
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded.length : 0;
    } catch (_) {
      return 0;
    }
  }

  // ==========================================
  // FEEDBACK & HAPTICS
  // ==========================================

  void _triggerHaptic() {
    if (_settings.hapticFeedback) {
      HapticFeedback.selectionClick();
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? red : const Color(0xFF171C31),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
  }

  // ==========================================
  // AKSI PENGATURAN
  // ==========================================

  Future<void> _updateSetting(
    AppSettings Function(AppSettings current) transform, {
    String? feedback,
  }) async {
    _triggerHaptic();

    final previous = _settings;
    final optimistic = transform(previous);
    setState(() {
      _settings = optimistic;
    });

    try {
      final saved = await SettingsStore.save(optimistic);
      if (!mounted) return;
      setState(() {
        _settings = saved;
      });
      if (feedback != null) {
        _showSnack(feedback);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _settings = previous;
      });
      _showSnack(
        _tr('Gagal menyimpan pengaturan.', 'Failed to save settings.'),
        isError: true,
      );
    }
  }

  Future<void> _stopTestAudio() async {
    try {
      await _tts.stop();
    } catch (_) {}

    if (mounted && _speakingTest) {
      setState(() {
        _speakingTest = false;
      });
    }
  }

  Future<void> _playTestAudio(
    double rate, {
    VoidCallback? onStateChanged,
  }) async {
    try {
      await _tts.stop();

      final language =
          _settings.defaultEnglishToIndonesian ? 'en-US' : 'id-ID';
      final sampleText = _settings.defaultEnglishToIndonesian
          ? 'Learning new words every day builds confidence.'
          : 'Belajar kosakata setiap hari meningkatkan kepercayaan diri.';

      final available = await _tts.isLanguageAvailable(language);
      if (!mounted) return;

      if (available != true) {
        _showSnack(
          _tr(
            'Bahasa pelafalan belum tersedia di perangkat ini.',
            'Speech language is not available on this device.',
          ),
        );
        return;
      }

      setState(() => _speakingTest = true);
      onStateChanged?.call();

      await _tts.setLanguage(language);
      await _tts.setSpeechRate(rate);
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);
      await _tts.awaitSpeakCompletion(true);

      if (!mounted) return;
      await _tts.speak(sampleText);
    } catch (_) {
      if (mounted) {
        _showSnack(
          _tr(
            'Pelafalan belum dapat diputar pada perangkat ini.',
            'Audio playback is unavailable on this device.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _speakingTest = false);
        onStateChanged?.call();
      }
    }
  }

  // ==========================================
  // PAKET BAHASA OFFLINE (DOWNLOAD / HAPUS)
  // ==========================================

  Future<void> _downloadOfflinePack(
    OfflineLanguagePack pack,
    StateSetter setSheetState,
  ) async {
    if (_downloadingPacks.containsKey(pack.code)) return;
    _triggerHaptic();

    setState(() => _downloadingPacks[pack.code] = 0.15);
    setSheetState(() {});

    for (final progress in [0.40, 0.72, 1.0]) {
      await Future<void>.delayed(const Duration(milliseconds: 240));
      if (!mounted) return;
      setState(() => _downloadingPacks[pack.code] = progress);
      setSheetState(() {});
    }

    final updatedCodes = {
      ..._settings.downloadedLanguageCodes,
      pack.code,
    }.toList();

    await _updateSetting(
      (s) => s.copyWith(downloadedLanguageCodes: updatedCodes),
    );

    if (!mounted) return;
    setState(() => _downloadingPacks.remove(pack.code));
    setSheetState(() {});

    _showSnack(
      _tr(
        'Paket offline ${pack.displayName(_settings.appLanguage)} siap digunakan.',
        '${pack.displayName(_settings.appLanguage)} offline pack is ready.',
      ),
    );
  }

  Future<void> _removeOfflinePack(
    OfflineLanguagePack pack,
    StateSetter setSheetState,
  ) async {
    _triggerHaptic();
    final updatedCodes = _settings.downloadedLanguageCodes
        .where((code) => code != pack.code)
        .toList();

    await _updateSetting(
      (s) => s.copyWith(downloadedLanguageCodes: updatedCodes),
    );

    if (!mounted) return;
    setSheetState(() {});
    _showSnack(
      _tr(
        'Paket offline ${pack.displayName(_settings.appLanguage)} dihapus.',
        '${pack.displayName(_settings.appLanguage)} offline pack removed.',
      ),
    );
  }

  Future<void> _openOfflinePacksSheet() async {
    if (_busy) return;
    _triggerHaptic();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final packs = _settings.offlinePacks;
            final installedCount = _settings.downloadedPackCount;
            final totalMb = _settings.downloadedPackSizeMb;

            return _SheetContainer(
              surface: _surface,
              ink: _ink,
              muted: _muted,
              border: _border,
              title: _tr('Paket bahasa offline', 'Offline language packs'),
              subtitle: _tr(
                'Unduh paket bahasa agar fitur terjemahan tetap bisa dipakai tanpa koneksi internet.',
                'Download language packs so you can translate without an internet connection.',
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _surfaceSoft,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: _badgeBg(
                                  const Color(0xFFDDF7EB),
                                  const Color(0xFF15382C),
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.offline_pin_rounded,
                                color: green,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _tr(
                                      '$installedCount paket terpasang ($totalMb MB)',
                                      '$installedCount packs installed ($totalMb MB)',
                                    ),
                                    style: TextStyle(
                                      color: _ink,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _tr(
                                      'Tersimpan lokal di perangkat',
                                      'Stored locally on this device',
                                    ),
                                    style: TextStyle(
                                      color: _muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Divider(height: 20, color: _border),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _tr(
                                  'Unduh hanya lewat Wi-Fi',
                                  'Download over Wi-Fi only',
                                ),
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Switch(
                              value: _settings.downloadOverWifiOnly,
                              onChanged: (val) async {
                                await _updateSetting(
                                  (s) => s.copyWith(downloadOverWifiOnly: val),
                                );
                                if (sheetContext.mounted) {
                                  setSheetState(() {});
                                }
                              },
                              activeThumbColor: Colors.white,
                              activeTrackColor: primary,
                              inactiveThumbColor: Colors.white,
                              inactiveTrackColor: _isDark
                                  ? const Color(0xFF343E5E)
                                  : const Color(0xFFD5DCEB),
                              trackOutlineColor:
                                  WidgetStateProperty.all(Colors.transparent),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...packs.map((pack) {
                    final downloadingProgress = _downloadingPacks[pack.code];
                    final isDownloading = downloadingProgress != null;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _surfaceSoft,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: pack.downloaded
                                ? green.withValues(alpha: 0.45)
                                : _border,
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: pack.downloaded
                                        ? _badgeBg(
                                            const Color(0xFFDDF7EB),
                                            const Color(0xFF15382C),
                                          )
                                        : _badgeBg(
                                            const Color(0xFFE9EEFF),
                                            const Color(0xFF232C4E),
                                          ),
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: Text(
                                    pack.code.toUpperCase(),
                                    style: TextStyle(
                                      color: pack.downloaded ? green : primary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        pack.displayName(_settings.appLanguage),
                                        style: TextStyle(
                                          color: _ink,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${pack.nativeName} • ${pack.sizeMb} MB',
                                        style: TextStyle(
                                          color: _muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (isDownloading)
                                  SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      value: downloadingProgress,
                                      strokeWidth: 2.5,
                                      color: primary,
                                    ),
                                  )
                                else if (pack.downloaded)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _badgeBg(
                                            const Color(0xFFDDF7EB),
                                            const Color(0xFF15382C),
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          _tr('Offline', 'Offline'),
                                          style: const TextStyle(
                                            color: green,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      IconButton(
                                        tooltip: _tr(
                                          'Hapus paket',
                                          'Remove pack',
                                        ),
                                        onPressed: () => _removeOfflinePack(
                                          pack,
                                          setSheetState,
                                        ),
                                        icon: Icon(
                                          Icons.delete_outline_rounded,
                                          color: _muted,
                                          size: 20,
                                        ),
                                        constraints: const BoxConstraints(
                                          minWidth: 34,
                                          minHeight: 34,
                                        ),
                                        padding: EdgeInsets.zero,
                                      ),
                                    ],
                                  )
                                else
                                  ElevatedButton.icon(
                                    onPressed: () => _downloadOfflinePack(
                                      pack,
                                      setSheetState,
                                    ),
                                    icon: const Icon(
                                      Icons.download_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      _tr('Unduh', 'Download'),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: primary,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (isDownloading) ...[
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: downloadingProgress,
                                  minHeight: 5,
                                  backgroundColor: _border,
                                  color: primary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ==========================================
  // MODAL: TEMA (TERANG / GELAP / SISTEM)
  // ==========================================

  String _themeLabel(AppThemePreference pref) {
    switch (pref) {
      case AppThemePreference.light:
        return _tr('Mode Terang', 'Light Mode');
      case AppThemePreference.dark:
        return _tr('Mode Gelap', 'Dark Mode');
      case AppThemePreference.system:
        return _tr('Ikuti Sistem', 'System Default');
    }
  }

  Future<void> _openThemeSheet() async {
    if (_busy) return;
    _triggerHaptic();

    final selected = await showModalBottomSheet<AppThemePreference>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _SheetContainer(
          surface: _surface,
          ink: _ink,
          muted: _muted,
          border: _border,
          title: _tr('Tema tampilan', 'Appearance theme'),
          subtitle: _tr(
            'Pilih tampilan terang, gelap, atau ikuti pengaturan perangkatmu.',
            'Choose light, dark, or match your device appearance.',
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetOptionTile(
                icon: Icons.light_mode_rounded,
                title: _tr('Mode Terang', 'Light Mode'),
                subtitle: _tr(
                  'Tampilan cerah dan bersih untuk penggunaan siang hari',
                  'Bright and clean interface for daytime use',
                ),
                selected:
                    _settings.themePreference == AppThemePreference.light,
                surfaceSoft: _surfaceSoft,
                ink: _ink,
                muted: _muted,
                border: _border,
                isDark: _isDark,
                onTap: () =>
                    Navigator.of(sheetContext).pop(AppThemePreference.light),
              ),
              const SizedBox(height: 10),
              _SheetOptionTile(
                icon: Icons.dark_mode_rounded,
                title: _tr('Mode Gelap', 'Dark Mode'),
                subtitle: _tr(
                  'Nyaman di mata saat belajar atau memindai di malam hari',
                  'Comfortable on the eyes when studying at night',
                ),
                selected:
                    _settings.themePreference == AppThemePreference.dark,
                surfaceSoft: _surfaceSoft,
                ink: _ink,
                muted: _muted,
                border: _border,
                isDark: _isDark,
                onTap: () =>
                    Navigator.of(sheetContext).pop(AppThemePreference.dark),
              ),
              const SizedBox(height: 10),
              _SheetOptionTile(
                icon: Icons.brightness_auto_rounded,
                title: _tr('Ikuti Sistem', 'System Default'),
                subtitle: _tr(
                  'Menyesuaikan tema gelap/terang perangkat secara otomatis',
                  'Automatically follows your device system theme',
                ),
                selected:
                    _settings.themePreference == AppThemePreference.system,
                surfaceSoft: _surfaceSoft,
                ink: _ink,
                muted: _muted,
                border: _border,
                isDark: _isDark,
                onTap: () =>
                    Navigator.of(sheetContext).pop(AppThemePreference.system),
              ),
            ],
          ),
        );
      },
    );

    if (selected == null || !mounted || selected == _settings.themePreference) {
      return;
    }

    await _updateSetting(
      (s) => s.copyWith(themePreference: selected),
      feedback: _tr(
        'Tema diubah ke ${_themeLabel(selected)}.',
        'Theme changed to ${_themeLabel(selected)}.',
      ),
    );
  }

  // ==========================================
  // MODAL: BAHASA APLIKASI (INDONESIA / ENGLISH)
  // ==========================================

  Future<void> _openAppLanguageSheet() async {
    if (_busy) return;
    _triggerHaptic();

    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _SheetContainer(
          surface: _surface,
          ink: _ink,
          muted: _muted,
          border: _border,
          title: _tr('Bahasa aplikasi', 'App language'),
          subtitle: _tr(
            'Pilih bahasa antarmuka menu dan panduan di LastSeen.',
            'Choose the interface language for LastSeen menus and guides.',
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetOptionTile(
                icon: Icons.language_rounded,
                title: 'Bahasa Indonesia',
                subtitle: 'Tampilan menu dalam Bahasa Indonesia',
                selected: _settings.appLanguage == 'id',
                surfaceSoft: _surfaceSoft,
                ink: _ink,
                muted: _muted,
                border: _border,
                isDark: _isDark,
                onTap: () => Navigator.of(sheetContext).pop('id'),
              ),
              const SizedBox(height: 10),
              _SheetOptionTile(
                icon: Icons.public_rounded,
                title: 'English',
                subtitle: 'Display menu and labels in English',
                selected: _settings.appLanguage == 'en',
                surfaceSoft: _surfaceSoft,
                ink: _ink,
                muted: _muted,
                border: _border,
                isDark: _isDark,
                onTap: () => Navigator.of(sheetContext).pop('en'),
              ),
            ],
          ),
        );
      },
    );

    if (selected == null || !mounted || selected == _settings.appLanguage) {
      return;
    }

    await _updateSetting(
      (s) => s.copyWith(appLanguage: selected),
      feedback: selected == 'en'
          ? 'App language changed to English.'
          : 'Bahasa aplikasi diubah ke Bahasa Indonesia.',
    );
  }

  // ==========================================
  // MODAL: PENGINGAT BELAJAR
  // ==========================================

  String _reminderSummary() {
    if (!_settings.studyReminderEnabled) {
      return _tr(
        'Belum aktif • Nyalakan pengingat harian',
        'Off • Turn on daily study reminders',
      );
    }

    final daysCount = _settings.reminderDays.length;
    final daysText = daysCount == 7
        ? _tr('Setiap hari', 'Every day')
        : _tr('$daysCount hari/minggu', '$daysCount days/week');
    return '${_settings.formattedReminderTime} • $daysText';
  }

  Future<void> _openReminderSheet() async {
    if (_busy) return;
    _triggerHaptic();

    bool enabled = _settings.studyReminderEnabled;
    int hour = _settings.reminderHour;
    int minute = _settings.reminderMinute;
    final days = _settings.reminderDays.toSet();

    final dayLabels = _isEn
        ? const [(1, 'Mon'), (2, 'Tue'), (3, 'Wed'), (4, 'Thu'), (5, 'Fri'), (6, 'Sat'), (7, 'Sun')]
        : const [(1, 'Sen'), (2, 'Sel'), (3, 'Rab'), (4, 'Kam'), (5, 'Jum'), (6, 'Sab'), (7, 'Min')];

    const presets = [
      (7, 0, '07:00'),
      (12, 30, '12:30'),
      (20, 0, '20:00'),
      (21, 30, '21:30'),
    ];

    final saved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final timeFormatted =
                '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

            return _SheetContainer(
              surface: _surface,
              ink: _ink,
              muted: _muted,
              border: _border,
              title: _tr('Pengingat belajar', 'Study reminder'),
              subtitle: _tr(
                'Atur jadwal rutin agar target kosakata harianmu tidak terlewat.',
                'Set a routine schedule so you never miss your daily vocabulary goal.',
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: _surfaceSoft,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _badgeBg(
                              const Color(0xFFFFEFD6),
                              const Color(0xFF3A2B15),
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.notifications_active_rounded,
                            color: orange,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _tr('Aktifkan pengingat', 'Enable reminder'),
                            style: TextStyle(
                              color: _ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Switch(
                          value: enabled,
                          onChanged: (val) {
                            setSheetState(() => enabled = val);
                          },
                          activeThumbColor: Colors.white,
                          activeTrackColor: primary,
                          inactiveThumbColor: Colors.white,
                          inactiveTrackColor: _isDark
                              ? const Color(0xFF343E5E)
                              : const Color(0xFFD5DCEB),
                          trackOutlineColor:
                              WidgetStateProperty.all(Colors.transparent),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _surfaceSoft,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _tr('Waktu pengingat', 'Reminder time'),
                                  style: TextStyle(
                                    color: _muted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  timeFormatted,
                                  style: TextStyle(
                                    color: _ink,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: TimeOfDay(
                                    hour: hour,
                                    minute: minute,
                                  ),
                                );
                                if (picked != null && sheetContext.mounted) {
                                  setSheetState(() {
                                    hour = picked.hour;
                                    minute = picked.minute;
                                    enabled = true;
                                  });
                                }
                              },
                              icon: const Icon(
                                Icons.access_time_rounded,
                                size: 17,
                              ),
                              label: Text(
                                _tr('Pilih jam', 'Pick time'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: primary,
                                backgroundColor: _surface,
                                side: BorderSide(color: _border),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: presets.map((p) {
                            final (ph, pm, label) = p;
                            final active = hour == ph && minute == pm;
                            return Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 3),
                                child: GestureDetector(
                                  onTap: () {
                                    setSheetState(() {
                                      hour = ph;
                                      minute = pm;
                                      enabled = true;
                                    });
                                  },
                                  child: Container(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: active
                                          ? _badgeBg(
                                              const Color(0xFFE9EEFF),
                                              const Color(0xFF242D52),
                                            )
                                          : _surface,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: active ? primary : _border,
                                      ),
                                    ),
                                    child: Text(
                                      label,
                                      style: TextStyle(
                                        color: active ? primary : _muted,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _tr('Hari aktif', 'Active days'),
                          style: TextStyle(
                            color: _muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: dayLabels.map((entry) {
                            final (dayNum, shortLabel) = entry;
                            final selected = days.contains(dayNum);
                            return Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 2),
                                child: GestureDetector(
                                  onTap: () {
                                    setSheetState(() {
                                      if (selected && days.length > 1) {
                                        days.remove(dayNum);
                                      } else {
                                        days.add(dayNum);
                                      }
                                    });
                                  },
                                  child: Container(
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: selected ? primary : _surface,
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(
                                        color: selected ? primary : _border,
                                      ),
                                    ),
                                    child: Text(
                                      shortLabel,
                                      style: TextStyle(
                                        color: selected ? Colors.white : _muted,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(sheetContext).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        _tr('Simpan jadwal', 'Save schedule'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (saved != true || !mounted) return;

    final sortedDays = days.toList()..sort();
    await _updateSetting(
      (s) => s.copyWith(
        studyReminderEnabled: enabled,
        reminderHour: hour,
        reminderMinute: minute,
        reminderDays: sortedDays,
      ),
      feedback: enabled
          ? _tr(
              'Pengingat belajar disimpan untuk ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}.',
              'Study reminder saved for ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}.',
            )
          : _tr('Pengingat belajar dimatikan.', 'Study reminder turned off.'),
    );
  }

  // ==========================================
  // MODAL: TARGET BELAJAR HARIAN
  // ==========================================

  Future<void> _openDailyGoalSheet() async {
    if (_busy) return;
    _triggerHaptic();

    final options = [
      (
        5,
        _tr('Santai', 'Casual'),
        _tr('5 kosakata per hari', '5 words per day'),
        Icons.spa_rounded,
      ),
      (
        10,
        _tr('Reguler', 'Regular'),
        _tr('10 kosakata per hari', '10 words per day'),
        Icons.menu_book_rounded,
      ),
      (
        15,
        _tr('Serius', 'Serious'),
        _tr('15 kosakata per hari', '15 words per day'),
        Icons.local_fire_department_rounded,
      ),
      (
        20,
        _tr('Intensif', 'Intensive'),
        _tr('20 kosakata per hari', '20 words per day'),
        Icons.rocket_launch_rounded,
      ),
    ];

    final currentGoal = _snapshot.dailyGoal;

    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _SheetContainer(
          surface: _surface,
          ink: _ink,
          muted: _muted,
          border: _border,
          title: _tr('Target belajar harian', 'Daily study goal'),
          subtitle: _tr(
            'Sesuaikan ritme belajar kosakata per hari sesuai waktumu.',
            'Adjust your daily vocabulary pace to match your schedule.',
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: options.map((option) {
              final (value, title, description, icon) = option;
              final active = currentGoal == value;

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _SheetOptionTile(
                  icon: icon,
                  title: title,
                  subtitle: description,
                  selected: active,
                  surfaceSoft: _surfaceSoft,
                  ink: _ink,
                  muted: _muted,
                  border: _border,
                  isDark: _isDark,
                  onTap: () => Navigator.of(sheetContext).pop(value),
                ),
              );
            }).toList(),
          ),
        );
      },
    );

    if (selected == null || !mounted || selected == currentGoal) return;

    try {
      await LearningStore.updateDailyGoal(selected);
      await _reload();
      _showSnack(
        _tr(
          'Target harian diperbarui menjadi $selected kata/hari.',
          'Daily goal updated to $selected words/day.',
        ),
      );
    } catch (_) {
      _showSnack(
        _tr('Gagal memperbarui target belajar.', 'Failed to update goal.'),
        isError: true,
      );
    }
  }

  // ==========================================
  // MODAL: ARAH BAHASA BAWAAN
  // ==========================================

  Future<void> _openLanguageSheet() async {
    if (_busy) return;
    _triggerHaptic();

    final selected = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _SheetContainer(
          surface: _surface,
          ink: _ink,
          muted: _muted,
          border: _border,
          title: _tr('Arah bahasa bawaan', 'Default translation direction'),
          subtitle: _tr(
            'Menentukan bahasa sumber dan tujuan saat memulai terjemahan atau pemindaian.',
            'Sets source and target languages for translation and scanning.',
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetOptionTile(
                icon: Icons.translate_rounded,
                title: 'English → Indonesia',
                subtitle: _tr(
                  'Cocok untuk membaca teks, buku, atau dokumen Inggris',
                  'Ideal for reading English texts, books, or documents',
                ),
                selected: _settings.defaultEnglishToIndonesian,
                surfaceSoft: _surfaceSoft,
                ink: _ink,
                muted: _muted,
                border: _border,
                isDark: _isDark,
                onTap: () => Navigator.of(sheetContext).pop(true),
              ),
              const SizedBox(height: 10),
              _SheetOptionTile(
                icon: Icons.g_translate_rounded,
                title: 'Indonesia → English',
                subtitle: _tr(
                  'Cocok untuk menyusun kalimat atau terjemahan ke Inggris',
                  'Ideal for composing sentences or translating to English',
                ),
                selected: !_settings.defaultEnglishToIndonesian,
                surfaceSoft: _surfaceSoft,
                ink: _ink,
                muted: _muted,
                border: _border,
                isDark: _isDark,
                onTap: () => Navigator.of(sheetContext).pop(false),
              ),
            ],
          ),
        );
      },
    );

    if (selected == null || !mounted) return;
    if (selected == _settings.defaultEnglishToIndonesian) return;

    await _updateSetting(
      (s) => s.copyWith(defaultEnglishToIndonesian: selected),
      feedback: selected
          ? _tr(
              'Arah bahasa: English → Indonesia.',
              'Direction: English → Indonesia.',
            )
          : _tr(
              'Arah bahasa: Indonesia → English.',
              'Direction: Indonesia → English.',
            ),
    );
  }

  // ==========================================
  // MODAL: KECEPATAN PELAFALAN (TTS)
  // ==========================================

  Future<void> _openSpeechRateSheet() async {
    if (_busy) return;
    _triggerHaptic();

    double tempRate = _settings.ttsSpeechRate;

    final presets = [
      (0.35, _tr('Lambat', 'Slow')),
      (0.45, 'Normal'),
      (0.58, _tr('Cepat', 'Fast')),
    ];

    final savedRate = await showModalBottomSheet<double>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            String rateDescriptor() {
              if (tempRate <= 0.38) return _tr('Lambat', 'Slow');
              if (tempRate >= 0.54) return _tr('Cepat', 'Fast');
              return 'Normal';
            }

            return _SheetContainer(
              surface: _surface,
              ink: _ink,
              muted: _muted,
              border: _border,
              title: _tr('Kecepatan pelafalan', 'Speech rate'),
              subtitle: _tr(
                'Atur tempo suara Text-to-Speech saat mendengarkan kosakata atau hasil scan.',
                'Adjust Text-to-Speech speed when listening to words or scan results.',
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _surfaceSoft,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Text(
                              rateDescriptor(),
                              style: TextStyle(
                                color: _ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: _pillBg,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                '${(tempRate / 0.45).toStringAsFixed(2)}×',
                                style: const TextStyle(
                                  color: primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: primary,
                            inactiveTrackColor: _border,
                            thumbColor: primary,
                            overlayColor: primary.withValues(alpha: 0.14),
                            trackHeight: 4,
                          ),
                          child: Slider(
                            min: 0.30,
                            max: 0.65,
                            divisions: 7,
                            value: tempRate.clamp(0.30, 0.65).toDouble(),
                            onChanged: (value) {
                              setSheetState(() {
                                tempRate = value;
                              });
                            },
                          ),
                        ),
                        Row(
                          children: presets.map((preset) {
                            final (value, label) = preset;
                            final isClose = (tempRate - value).abs() < 0.04;
                            return Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 3),
                                child: OutlinedButton(
                                  onPressed: () {
                                    setSheetState(() {
                                      tempRate = value;
                                    });
                                  },
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: isClose
                                        ? _badgeBg(
                                            const Color(0xFFE9EEFF),
                                            const Color(0xFF242D52),
                                          )
                                        : _surface,
                                    foregroundColor: isClose ? primary : _muted,
                                    side: BorderSide(
                                      color: isClose ? primary : _border,
                                    ),
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  child: Text(
                                    label,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            if (_speakingTest) {
                              _stopTestAudio().then((_) {
                                if (sheetContext.mounted) {
                                  setSheetState(() {});
                                }
                              });
                            } else {
                              _playTestAudio(
                                tempRate,
                                onStateChanged: () {
                                  if (sheetContext.mounted) {
                                    setSheetState(() {});
                                  }
                                },
                              );
                            }
                          },
                          icon: Icon(
                            _speakingTest
                                ? Icons.stop_rounded
                                : Icons.volume_up_rounded,
                            size: 19,
                          ),
                          label: Text(
                            _speakingTest
                                ? _tr('Hentikan', 'Stop')
                                : _tr('Tes suara', 'Test voice'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 50),
                            foregroundColor: primary,
                            backgroundColor: _surface,
                            side: BorderSide(color: _border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            _stopTestAudio();
                            Navigator.of(sheetContext).pop(tempRate);
                          },
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 50),
                            backgroundColor: primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Text(
                            _tr('Simpan', 'Save'),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    await _stopTestAudio();

    if (savedRate == null || !mounted) return;

    await _updateSetting(
      (s) => s.copyWith(ttsSpeechRate: savedRate),
      feedback: _tr(
        'Kecepatan pelafalan diperbarui.',
        'Speech rate updated.',
      ),
    );
  }

  // ==========================================
  // MODAL: RINGKASAN DATA LOKAL
  // ==========================================

  void _openStorageSummarySheet() {
    _triggerHaptic();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _SheetContainer(
          surface: _surface,
          ink: _ink,
          muted: _muted,
          border: _border,
          title: _tr('Ringkasan data lokal', 'Local storage summary'),
          subtitle: _tr(
            'Seluruh kosakata, paket bahasa offline, dan progres belajarmu tersimpan aman di perangkat ini.',
            'All vocabulary, offline language packs, and study progress are stored locally on this device.',
          ),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _surfaceSoft,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _border),
            ),
            child: Column(
              children: [
                _summaryRow(
                  label: _tr('Paket bahasa offline', 'Offline language packs'),
                  value:
                      '${_settings.downloadedPackCount} (${_settings.downloadedPackSizeMb} MB)',
                  valueColor: green,
                ),
                Divider(height: 22, color: _border),
                _summaryRow(
                  label: _tr('Kosakata Smart Learning', 'Smart Learning words'),
                  value: _tr(
                    '${_snapshot.savedCount} kata',
                    '${_snapshot.savedCount} words',
                  ),
                  valueColor: primary,
                ),
                Divider(height: 22, color: _border),
                _summaryRow(
                  label: _tr('Status: Perlu Review', 'Status: Needs Review'),
                  value: _tr(
                    '${_snapshot.reviewCount} kata',
                    '${_snapshot.reviewCount} words',
                  ),
                  valueColor: orange,
                ),
                Divider(height: 22, color: _border),
                _summaryRow(
                  label: _tr('Status: Dikuasai', 'Status: Mastered'),
                  value: _tr(
                    '${_snapshot.masteredCount} kata',
                    '${_snapshot.masteredCount} words',
                  ),
                  valueColor: green,
                ),
                Divider(height: 22, color: _border),
                _summaryRow(
                  label: _tr('Kosakata Library', 'Library vocabulary'),
                  value: _tr('$_libraryCount kata', '$_libraryCount words'),
                ),
                Divider(height: 22, color: _border),
                _summaryRow(
                  label: _tr('Streak aktif', 'Active streak'),
                  value: _tr(
                    '${_snapshot.streakDays} hari',
                    '${_snapshot.streakDays} days',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _summaryRow({
    required String label,
    required String value,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: _muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? _ink,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  // ==========================================
  // MODAL: PANDUAN & PRIVASI
  // ==========================================

  void _openGuideSheet() {
    _triggerHaptic();

    final steps = [
      (
        Icons.document_scanner_outlined,
        primary,
        _badgeBg(const Color(0xFFE9EEFF), const Color(0xFF232C4E)),
        _tr('1. Pindai Teks dengan Kamera', '1. Scan Text with Camera'),
        _tr(
          'Gunakan tab Scan untuk membaca teks bahasa Inggris atau Indonesia secara langsung atau dari foto galeri.',
          'Use the Scan tab to capture text directly with your camera or from your gallery.',
        ),
      ),
      (
        Icons.offline_pin_outlined,
        purple,
        _badgeBg(const Color(0xFFF0E8FF), const Color(0xFF2F234E)),
        _tr('2. Terjemahkan & Mode Offline', '2. Translate & Offline Mode'),
        _tr(
          'Unduh paket bahasa offline di Pengaturan agar kamu tetap bisa menerjemahkan saat tanpa jaringan.',
          'Download offline language packs in Settings to keep translating without internet.',
        ),
      ),
      (
        Icons.school_outlined,
        green,
        _badgeBg(const Color(0xFFDDF7EB), const Color(0xFF15382C)),
        _tr('3. Latih dengan Flashcard & Quiz', '3. Practice with Flashcards & Quiz'),
        _tr(
          'Aktifkan pengingat belajar harian dan pantau target kosakata di tab Learn.',
          'Enable daily study reminders and track your vocabulary goal in the Learn tab.',
        ),
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _SheetContainer(
          surface: _surface,
          ink: _ink,
          muted: _muted,
          border: _border,
          title: _tr('Cara kerja LastSeen', 'How LastSeen works'),
          subtitle: _tr(
            'Alur ringkas Scan • Translate • Learn.',
            'Quick workflow: Scan • Translate • Learn.',
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: steps.map((step) {
              final (icon, fg, bg, title, body) = step;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _surfaceSoft,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(icon, color: fg, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                color: _ink,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              body,
                              style: TextStyle(
                                color: _muted,
                                fontSize: 12,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  void _openPrivacySheet() {
    _triggerHaptic();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _SheetContainer(
          surface: _surface,
          ink: _ink,
          muted: _muted,
          border: _border,
          title: _tr('Privasi & mode offline', 'Privacy & offline mode'),
          subtitle: _tr(
            'Bagaimana LastSeen menangani foto, paket bahasa, dan data belajarmu.',
            'How LastSeen handles photos, language packs, and your study data.',
          ),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _surfaceSoft,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PrivacyBullet(
                  icon: Icons.camera_enhance_outlined,
                  title: _tr(
                    'OCR berjalan di perangkat',
                    'On-device OCR processing',
                  ),
                  description: _tr(
                    'Pemindaian teks kamera menggunakan Google ML Kit di perangkat dan foto sementara otomatis dibersihkan.',
                    'Camera text scanning runs on-device via Google ML Kit and temporary photos are cleaned automatically.',
                  ),
                  ink: _ink,
                  muted: _muted,
                  badgeBg: _badgeBg(
                    const Color(0xFFDDF7EB),
                    const Color(0xFF15382C),
                  ),
                ),
                const SizedBox(height: 14),
                _PrivacyBullet(
                  icon: Icons.storage_rounded,
                  title: _tr(
                    'Data belajar & paket offline lokal',
                    'Local study data & offline packs',
                  ),
                  description: _tr(
                    'Target harian, jadwal pengingat, paket bahasa offline, dan kosakata disimpan lokal tanpa perlu login.',
                    'Daily goals, reminder schedules, offline packs, and vocabulary are stored locally without requiring an account.',
                  ),
                  ink: _ink,
                  muted: _muted,
                  badgeBg: _badgeBg(
                    const Color(0xFFDDF7EB),
                    const Color(0xFF15382C),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==========================================
  // KONFIRMASI AKSI RESET / HAPUS
  // ==========================================

  Future<bool> _confirmAction({
    required String title,
    required String description,
    required String confirmLabel,
    Color confirmColor = red,
  }) async {
    _triggerHaptic();

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _SheetContainer(
          surface: _surface,
          ink: _ink,
          muted: _muted,
          border: _border,
          title: title,
          subtitle: description,
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(sheetContext).pop(false),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    foregroundColor: _ink,
                    backgroundColor: _surface,
                    side: BorderSide(color: _border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    _tr('Batal', 'Cancel'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(sheetContext).pop(true),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    backgroundColor: confirmColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    confirmLabel,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );

    return confirmed == true;
  }

  Future<void> _resetSettings() async {
    if (_busy) return;

    final confirmed = await _confirmAction(
      title: _tr(
        'Kembalikan pengaturan awal?',
        'Restore default settings?',
      ),
      description: _tr(
        'Tema, bahasa aplikasi, jadwal pengingat, dan kecepatan suara akan dikembalikan ke bawaan. Kosakata tidak dihapus.',
        'Theme, app language, reminder schedule, and voice speed will be reset to defaults. Your vocabulary stays safe.',
      ),
      confirmLabel: _tr('Reset pengaturan', 'Reset settings'),
      confirmColor: primary,
    );

    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      final reset = await SettingsStore.reset();
      if (!mounted) return;
      setState(() {
        _settings = reset;
      });
      _showSnack(
        _tr(
          'Pengaturan dikembalikan ke bawaan.',
          'Settings restored to default.',
        ),
      );
    } catch (_) {
      _showSnack(
        _tr('Gagal mereset pengaturan.', 'Failed to reset settings.'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetProgress() async {
    if (_busy) return;

    final confirmed = await _confirmAction(
      title: _tr('Reset progres & streak?', 'Reset progress & streak?'),
      description: _tr(
        'Hitungan kata hari ini dan streak harian akan dimulai ulang dari 0. Koleksi kosakata tetap aman.',
        'Today’s count and daily streak will restart from 0. Your saved vocabulary remains intact.',
      ),
      confirmLabel: _tr('Reset progres', 'Reset progress'),
      confirmColor: orange,
    );

    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      await LearningStore.resetProgress();
      await _reload();
      _showSnack(
        _tr(
          'Progres harian dan streak telah direset.',
          'Daily progress and streak reset.',
        ),
      );
    } catch (_) {
      _showSnack(
        _tr('Gagal mereset progres belajar.', 'Failed to reset progress.'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearAllVocabulary() async {
    if (_busy) return;

    final confirmed = await _confirmAction(
      title: _tr('Hapus semua kosakata?', 'Delete all vocabulary?'),
      description: _tr(
        'Seluruh kosakata yang tersimpan di Smart Learning maupun Library akan dihapus permanen dari perangkat ini.',
        'All words saved in Smart Learning and Library will be permanently deleted from this device.',
      ),
      confirmLabel: _tr('Hapus semua', 'Delete all'),
      confirmColor: red,
    );

    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      await LearningStore.clearAllWords();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_libraryStorageKey);
      await _reload();
      _showSnack(
        _tr(
          'Seluruh kosakata berhasil dihapus.',
          'All vocabulary deleted.',
        ),
      );
    } catch (_) {
      _showSnack(
        _tr('Gagal menghapus kosakata.', 'Failed to delete vocabulary.'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ==========================================
  // WIDGET: HEADER
  // ==========================================

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _tr('Pengaturan', 'Settings'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _ink,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.9,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _tr(
                  'Atur paket offline, tema, bahasa, dan pengingat belajarmu.',
                  'Manage offline packs, theme, language, and study reminders.',
                ),
                style: TextStyle(
                  color: _muted,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: _isDark ? 0.25 : 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset(
              'assets/Logo/logo.png',
              width: 38,
              height: 38,
              fit: BoxFit.cover,
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // WIDGET: HERO SUMMARY CARD
  // ==========================================

  Widget _buildHeroCard() {
    final goal = _snapshot.dailyGoal;
    final goalLabel = goal == null
        ? _tr('Belum dipilih', 'Not set')
        : _tr('$goal kata / hari', '$goal words / day');
    final totalWords = _snapshot.savedCount;

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF4265F0),
            Color(0xFF5654F2),
            Color(0xFF7448F8),
          ],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: _isDark ? 0.30 : 0.22),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -105,
            right: -80,
            child: IgnorePointer(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -130,
            left: -90,
            child: IgnorePointer(
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            color: Colors.white,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _tr('PROFIL BELAJAR', 'STUDY PROFILE'),
                            style: const TextStyle(
                              color: Color(0xFFDCE4FF),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.local_fire_department_rounded,
                            color: Color(0xFFFFD43B),
                            size: 16,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _tr(
                              '${_snapshot.streakDays} hari',
                              '${_snapshot.streakDays} days',
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _tr('Target harian aktif', 'Active daily goal'),
                            style: const TextStyle(
                              color: Color(0xFFDCE4FF),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            goalLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      child: InkWell(
                        onTap: _openDailyGoalSheet,
                        borderRadius: BorderRadius.circular(24),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Text(
                            goal == null
                                ? _tr('Pilih', 'Select')
                                : _tr('Ubah', 'Edit'),
                            style: const TextStyle(
                              color: primary,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _heroStatPill(
                      '$totalWords',
                      _tr('Tersimpan', 'Saved'),
                    ),
                    const SizedBox(width: 8),
                    _heroStatPill(
                      '${_snapshot.masteredCount}',
                      _tr('Dikuasai', 'Mastered'),
                    ),
                    const SizedBox(width: 8),
                    _heroStatPill(
                      '${_settings.downloadedPackCount}',
                      _tr('Offline Pack', 'Offline Packs'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroStatPill(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFDCE4FF),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // WIDGET: SECTION & CARD BUILDERS
  // ==========================================

  Widget _sectionLabel(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        title,
        style: TextStyle(
          color: _ink,
          fontSize: 16,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.2,
        ),
      ),
    );
  }

  Widget _settingsCard(List<Widget> children) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (i < children.length - 1) {
        items.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Divider(height: 1, color: _border),
          ),
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: _isDark ? 0.22 : 0.035),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: Material(
          color: _surface,
          child: Column(children: items),
        ),
      ),
    );
  }

  Widget _navigationTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    String? trailingBadge,
    Color? trailingBadgeColor,
    Color? trailingBadgeBg,
    VoidCallback? onTap,
    bool isDestructive = false,
  }) {
    return InkWell(
      onTap: _busy ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: isDestructive ? red : _ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: _muted,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            if (trailingBadge != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: trailingBadgeBg ?? _pillBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  trailingBadge,
                  style: TextStyle(
                    color: trailingBadgeColor ?? primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              color: isDestructive ? red.withValues(alpha: 0.7) : _muted,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _switchTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return InkWell(
      onTap: _busy ? null : () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: _ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: _muted,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Switch(
              value: value,
              onChanged: _busy ? null : onChanged,
              activeThumbColor: Colors.white,
              activeTrackColor: primary,
              inactiveThumbColor: Colors.white,
              inactiveTrackColor: _isDark
                  ? const Color(0xFF343E5E)
                  : const Color(0xFFD5DCEB),
              trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // BUILD UTAMA
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final embedded = MainTabShell.isEmbedded(context);
    final goal = _snapshot.dailyGoal;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: primary),
                    )
                  : ListView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                      children: [
                        _buildHeader(),
                        const SizedBox(height: 22),
                        _buildHeroCard(),
                        const SizedBox(height: 24),

                        // ==============================
                        // TERJEMAHAN & PAKET OFFLINE
                        // ==============================
                        _sectionLabel(
                          _tr('Terjemahan & Bahasa', 'Translation & Languages'),
                        ),
                        _settingsCard([
                          _navigationTile(
                            icon: Icons.cloud_download_outlined,
                            iconColor: green,
                            iconBg: _badgeBg(
                              const Color(0xFFDDF7EB),
                              const Color(0xFF15382C),
                            ),
                            title: _tr(
                              'Paket bahasa offline',
                              'Offline language packs',
                            ),
                            subtitle: _tr(
                              'Terjemahkan tanpa jaringan (${_settings.downloadedPackSizeMb} MB terpakai)',
                              'Translate without internet (${_settings.downloadedPackSizeMb} MB used)',
                            ),
                            trailingBadge: _tr(
                              '${_settings.downloadedPackCount} bahasa',
                              '${_settings.downloadedPackCount} packs',
                            ),
                            trailingBadgeColor: green,
                            trailingBadgeBg: _badgeBg(
                              const Color(0xFFDDF7EB),
                              const Color(0xFF15382C),
                            ),
                            onTap: _openOfflinePacksSheet,
                          ),
                          _navigationTile(
                            icon: Icons.translate_rounded,
                            iconColor: primary,
                            iconBg: _badgeBg(
                              const Color(0xFFE9EEFF),
                              const Color(0xFF232C4E),
                            ),
                            title: _tr(
                              'Arah bahasa bawaan',
                              'Default language direction',
                            ),
                            subtitle: _settings.languageDirectionLabel,
                            trailingBadge: _settings.defaultEnglishToIndonesian
                                ? 'EN → ID'
                                : 'ID → EN',
                            onTap: _openLanguageSheet,
                          ),
                          _switchTile(
                            icon: Icons.document_scanner_outlined,
                            iconColor: purple,
                            iconBg: _badgeBg(
                              const Color(0xFFF0E8FF),
                              const Color(0xFF2F234E),
                            ),
                            title: _tr(
                              'Simpan riwayat scan',
                              'Save scan history',
                            ),
                            subtitle: _tr(
                              'Catat hasil teks yang dipindai untuk dipelajari lagi',
                              'Save scanned text results for later study',
                            ),
                            value: _settings.autoSaveScanHistory,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(autoSaveScanHistory: val),
                            ),
                          ),
                        ]),

                        const SizedBox(height: 22),

                        // ==============================
                        // TAMPILAN & BAHASA APLIKASI
                        // ==============================
                        _sectionLabel(
                          _tr('Tampilan & Bahasa Aplikasi', 'Appearance & App Language'),
                        ),
                        _settingsCard([
                          _navigationTile(
                            icon: _isDark
                                ? Icons.dark_mode_rounded
                                : Icons.light_mode_rounded,
                            iconColor: purple,
                            iconBg: _badgeBg(
                              const Color(0xFFF0E8FF),
                              const Color(0xFF2F234E),
                            ),
                            title: _tr('Tema aplikasi', 'App theme'),
                            subtitle: _tr(
                              'Mode terang, mode gelap, atau ikuti sistem',
                              'Light mode, dark mode, or follow system',
                            ),
                            trailingBadge: _themeLabel(_settings.themePreference),
                            onTap: _openThemeSheet,
                          ),
                          _navigationTile(
                            icon: Icons.language_rounded,
                            iconColor: cyan,
                            iconBg: _badgeBg(
                              const Color(0xFFDFF5F7),
                              const Color(0xFF153740),
                            ),
                            title: _tr('Bahasa aplikasi', 'App language'),
                            subtitle: _tr(
                              'Pilih bahasa menu dan petunjuk LastSeen',
                              'Choose menu and instruction language',
                            ),
                            trailingBadge:
                                _isEn ? 'English' : 'Indonesia',
                            onTap: _openAppLanguageSheet,
                          ),
                          _switchTile(
                            icon: Icons.vibration_rounded,
                            iconColor: _muted,
                            iconBg: _badgeBg(
                              const Color(0xFFF0F2FA),
                              const Color(0xFF252D46),
                            ),
                            title: _tr('Getaran umpan balik', 'Haptic feedback'),
                            subtitle: _tr(
                              'Sentuhan halus saat mengganti opsi dan latihan',
                              'Subtle feedback when toggling options and reviewing',
                            ),
                            value: _settings.hapticFeedback,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(hapticFeedback: val),
                            ),
                          ),
                        ]),

                        const SizedBox(height: 22),

                        // ==============================
                        // BELAJAR, PENGINGAT & SUARA
                        // ==============================
                        _sectionLabel(
                          _tr('Belajar, Pengingat & Suara', 'Study, Reminder & Audio'),
                        ),
                        _settingsCard([
                          _navigationTile(
                            icon: Icons.notifications_active_outlined,
                            iconColor: orange,
                            iconBg: _badgeBg(
                              const Color(0xFFFFEFD6),
                              const Color(0xFF3A2B15),
                            ),
                            title: _tr('Pengingat belajar', 'Study reminder'),
                            subtitle: _reminderSummary(),
                            trailingBadge: _settings.studyReminderEnabled
                                ? _settings.formattedReminderTime
                                : _tr('Mati', 'Off'),
                            trailingBadgeColor:
                                _settings.studyReminderEnabled ? orange : _muted,
                            trailingBadgeBg: _settings.studyReminderEnabled
                                ? _badgeBg(
                                    const Color(0xFFFFEFD6),
                                    const Color(0xFF3A2B15),
                                  )
                                : _pillBg,
                            onTap: _openReminderSheet,
                          ),
                          _navigationTile(
                            icon: Icons.flag_rounded,
                            iconColor: primary,
                            iconBg: _badgeBg(
                              const Color(0xFFE9EEFF),
                              const Color(0xFF232C4E),
                            ),
                            title: _tr(
                              'Target belajar harian',
                              'Daily study goal',
                            ),
                            subtitle: goal == null
                                ? _tr(
                                    'Pilih jumlah kata yang ingin dipelajari',
                                    'Choose how many words to study daily',
                                  )
                                : _tr(
                                    'Saat ini $goal kosakata per hari',
                                    'Currently $goal words per day',
                                  ),
                            trailingBadge: goal == null
                                ? _tr('Atur', 'Set')
                                : _tr('$goal kata', '$goal words'),
                            onTap: _openDailyGoalSheet,
                          ),
                          _navigationTile(
                            icon: Icons.record_voice_over_rounded,
                            iconColor: purple,
                            iconBg: _badgeBg(
                              const Color(0xFFF0E8FF),
                              const Color(0xFF2F234E),
                            ),
                            title: _tr(
                              'Kecepatan pelafalan suara',
                              'TTS speech speed',
                            ),
                            subtitle: _tr(
                              'Sesuaikan tempo Text-to-Speech saat mendengar kata',
                              'Adjust Text-to-Speech tempo for vocabulary audio',
                            ),
                            trailingBadge: _settings.speechRateLabel,
                            onTap: _openSpeechRateSheet,
                          ),
                          _switchTile(
                            icon: Icons.volume_up_rounded,
                            iconColor: cyan,
                            iconBg: _badgeBg(
                              const Color(0xFFDFF5F7),
                              const Color(0xFF153740),
                            ),
                            title: _tr(
                              'Putar pelafalan otomatis',
                              'Auto-play pronunciation',
                            ),
                            subtitle: _tr(
                              'Bacakan kata secara otomatis saat membuka flashcard',
                              'Automatically speak words when opening flashcards',
                            ),
                            value: _settings.autoPlayAudio,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(autoPlayAudio: val),
                            ),
                          ),
                          _switchTile(
                            icon: Icons.auto_awesome_rounded,
                            iconColor: orange,
                            iconBg: _badgeBg(
                              const Color(0xFFFFEFD6),
                              const Color(0xFF3A2B15),
                            ),
                            title: _tr(
                              'Prioritas review adaptif',
                              'Adaptive review priority',
                            ),
                            subtitle: _tr(
                              'Dahulukan kata yang perlu diulang saat latihan',
                              'Prioritize words marked for review during study',
                            ),
                            value: _settings.adaptiveReviewReminder,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(adaptiveReviewReminder: val),
                            ),
                          ),
                          _switchTile(
                            icon: Icons.notes_rounded,
                            iconColor: green,
                            iconBg: _badgeBg(
                              const Color(0xFFDDF7EB),
                              const Color(0xFF15382C),
                            ),
                            title: _tr(
                              'Contoh kalimat di flashcard',
                              'Show examples on flashcards',
                            ),
                            subtitle: _tr(
                              'Tampilkan konteks kalimat saat membalik kartu',
                              'Show sentence context when flipping flashcards',
                            ),
                            value: _settings.showFlashcardExamples,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(showFlashcardExamples: val),
                            ),
                          ),
                        ]),

                        const SizedBox(height: 22),

                        // ==============================
                        // DATA & PENYIMPANAN
                        // ==============================
                        _sectionLabel(
                          _tr('Data & Penyimpanan', 'Data & Storage'),
                        ),
                        _settingsCard([
                          _navigationTile(
                            icon: Icons.pie_chart_outline_rounded,
                            iconColor: cyan,
                            iconBg: _badgeBg(
                              const Color(0xFFDFF5F7),
                              const Color(0xFF153740),
                            ),
                            title: _tr(
                              'Ringkasan penyimpanan lokal',
                              'Local storage summary',
                            ),
                            subtitle: _tr(
                              '${_snapshot.savedCount + _libraryCount} kata • ${_settings.downloadedPackSizeMb} MB paket offline',
                              '${_snapshot.savedCount + _libraryCount} words • ${_settings.downloadedPackSizeMb} MB offline packs',
                            ),
                            onTap: _openStorageSummarySheet,
                          ),
                          _navigationTile(
                            icon: Icons.tune_rounded,
                            iconColor: primary,
                            iconBg: _badgeBg(
                              const Color(0xFFE9EEFF),
                              const Color(0xFF232C4E),
                            ),
                            title: _tr(
                              'Reset pengaturan bawaan',
                              'Restore default settings',
                            ),
                            subtitle: _tr(
                              'Kembalikan tema, bahasa, dan preferensi ke awal',
                              'Reset theme, language, and preferences to default',
                            ),
                            onTap: _resetSettings,
                          ),
                          _navigationTile(
                            icon: Icons.restart_alt_rounded,
                            iconColor: orange,
                            iconBg: _badgeBg(
                              const Color(0xFFFFEFD6),
                              const Color(0xFF3A2B15),
                            ),
                            title: _tr(
                              'Reset progres & streak',
                              'Reset progress & streak',
                            ),
                            subtitle: _tr(
                              'Mulai ulang hitungan harian tanpa menghapus kosakata',
                              'Restart daily counts without deleting vocabulary',
                            ),
                            onTap: _resetProgress,
                          ),
                          _navigationTile(
                            icon: Icons.delete_outline_rounded,
                            iconColor: red,
                            iconBg: _badgeBg(
                              const Color(0xFFFFECEF),
                              const Color(0xFF3D1E28),
                            ),
                            title: _tr(
                              'Hapus semua kosakata',
                              'Delete all vocabulary',
                            ),
                            subtitle: _tr(
                              'Bersihkan seluruh daftar kosakata tersimpan',
                              'Clear all saved vocabulary entries',
                            ),
                            isDestructive: true,
                            onTap: _clearAllVocabulary,
                          ),
                        ]),

                        const SizedBox(height: 22),

                        // ==============================
                        // TENTANG LASTSEEN
                        // ==============================
                        _sectionLabel(_tr('Tentang LastSeen', 'About LastSeen')),
                        _settingsCard([
                          _navigationTile(
                            icon: Icons.help_outline_rounded,
                            iconColor: purple,
                            iconBg: _badgeBg(
                              const Color(0xFFF0E8FF),
                              const Color(0xFF2F234E),
                            ),
                            title: _tr(
                              'Panduan singkat fitur',
                              'Quick feature guide',
                            ),
                            subtitle: _tr(
                              'Pelajari alur Scan, Translate, dan Smart Learning',
                              'Learn Scan, Translate, and Smart Learning flow',
                            ),
                            onTap: _openGuideSheet,
                          ),
                          _navigationTile(
                            icon: Icons.shield_outlined,
                            iconColor: green,
                            iconBg: _badgeBg(
                              const Color(0xFFDDF7EB),
                              const Color(0xFF15382C),
                            ),
                            title: _tr(
                              'Privasi & mode offline',
                              'Privacy & offline mode',
                            ),
                            subtitle: _tr(
                              'Informasi pemrosesan kamera dan penyimpanan lokal',
                              'Camera processing and local storage details',
                            ),
                            onTap: _openPrivacySheet,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: _badgeBg(
                                      const Color(0xFFF0F2FA),
                                      const Color(0xFF252D46),
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    Icons.info_outline_rounded,
                                    color: _muted,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _tr('Versi aplikasi', 'App version'),
                                        style: TextStyle(
                                          color: _ink,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'LastSeen • Scan • Translate • Learn',
                                        style: TextStyle(
                                          color: _muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _pillBg,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'v1.0.0',
                                    style: TextStyle(
                                      color: _ink,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ]),
                      ],
                    ),
            ),
            if (!embedded)
              BottomNav(
                currentIndex: 4,
                onChanged: (index) {
                  _stopTestAudio();
                  openTab(context, index);
                },
              ),
          ],
        ),
      ),
    );
  }
}

// ==============================================
// KOMPONEN MODAL BOTTOM SHEET LASTSEEN
// ==============================================

class _SheetContainer extends StatelessWidget {
  const _SheetContainer({
    required this.surface,
    required this.ink,
    required this.muted,
    required this.border,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final Color surface;
  final Color ink;
  final Color muted;
  final Color border;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          border: Border(top: BorderSide(color: border)),
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 5,
                  decoration: BoxDecoration(
                    color: border,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                title,
                style: TextStyle(
                  color: ink,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  color: muted,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetOptionTile extends StatelessWidget {
  const _SheetOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.surfaceSoft,
    required this.ink,
    required this.muted,
    required this.border,
    required this.isDark,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final Color surfaceSoft;
  final Color ink;
  final Color muted;
  final Color border;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const primary = Color(0xFF4664F2);
    final selectedBg =
        isDark ? const Color(0xFF232D54) : const Color(0xFFE9EEFF);
    final iconBg = isDark ? const Color(0xFF253058) : const Color(0xFFE9EEFF);

    return Material(
      color: selected ? selectedBg : surfaceSoft,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? primary : border,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selected ? primary : iconBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: selected ? Colors.white : primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: muted,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.chevron_right_rounded,
                color: selected ? primary : muted,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrivacyBullet extends StatelessWidget {
  const _PrivacyBullet({
    required this.icon,
    required this.title,
    required this.description,
    required this.ink,
    required this.muted,
    required this.badgeBg,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color ink;
  final Color muted;
  final Color badgeBg;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: badgeBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: const Color(0xFF15A879), size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
