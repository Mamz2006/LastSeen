import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../nav.dart';
import '../services/learning_store.dart';
import '../services/offline_ai_service.dart';
import '../services/pdf_history_store.dart';
import '../services/quiz_history_store.dart';
import '../services/settings_store.dart';
import '../theme/app_colors.dart';
import '../theme/theme_extensions.dart';
import '../widgets/bottom_nav.dart';

// ==============================================
// LASTSEEN - PENGATURAN
//
// Fitur:
// - Paket Bahasa Offline (Unduh / Hapus On-Device)
// - Mode Terjemahan Hibrida (Online / Offline / Auto)
// - Tema Tampilan (Terang / Gelap)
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

  AppThemeColors get colors => context.appColors;
  Color get primary => colors.primary;
  Color get purple => colors.secondary;
  Color get green => colors.success;
  Color get orange => colors.warning;
  Color get cyan => _isDark ? const Color(0xFF66D9E8) : const Color(0xFF12A4B7);
  Color get red => colors.error;

  // ==========================================
  // CONTROLLER & STATE
  // ==========================================

  final FlutterTts _tts = FlutterTts();

  AppSettings _settings = const AppSettings();
  LearningSnapshot _snapshot = LearningSnapshot.empty();

  int _pdfCount = 0;
  String _pdfStorageSize = '0 B';
  bool _pdfStorageFailed = false;
  int _quizCount = 0;
  bool _quizStorageFailed = false;
  bool _sheetOpen = false;
  bool _foreground = true;
  int _audioSession = 0;
  bool _loading = true;
  bool _busy = false;
  bool _tabVisible = false;
  bool _speakingTest = false;

  bool _loadFailed = false;
  int _reloadGeneration = 0;

  Timer? _reloadTimer;

  bool get _isEn => _settings.appLanguage == 'en';

  String _tr(String id, String en) => _isEn ? en : id;

  // ==========================================
  // PALET TEMA ADAPTIF (TERANG / GELAP)
  // ==========================================

  bool get _isDark => context.isDarkMode;
  Color get _bg => colors.background;
  Color get _surface => colors.surface;
  Color get _surfaceSoft => Color.lerp(colors.surface, colors.selected, 0.28)!;
  Color get _ink => colors.ink;
  Color get _muted => colors.muted;
  Color get _border => colors.border;
  Color get _pillBg => colors.selected;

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
    PdfHistoryStore.changes.addListener(_onStoreChanged);
    QuizHistoryStore.changes.addListener(_onStoreChanged);
    SettingsStore.notifier.addListener(_onSettingsChanged);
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
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      _reload();
    } else {
      _stopTestAudio();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LearningStore.changes.removeListener(_onStoreChanged);
    PdfHistoryStore.changes.removeListener(_onStoreChanged);
    QuizHistoryStore.changes.removeListener(_onStoreChanged);
    SettingsStore.notifier.removeListener(_onSettingsChanged);
    _reloadGeneration++;
    ++_audioSession;
    _reloadTimer?.cancel();
    _tts.stop();
    super.dispose();
  }

  void _onSettingsChanged() {
    if (mounted) setState(() => _settings = SettingsStore.notifier.value);
  }

  // Semua sheet menggunakan pengunci yang sama.
  Future<T?> _showSettingsSheet<T>({required WidgetBuilder builder}) async {
    if (!mounted ||
        !_tabVisible ||
        !_foreground ||
        _busy ||
        _sheetOpen ||
        ModalRoute.of(context)?.isCurrent == false) {
      return null;
    }
    _sheetOpen = true;
    try {
      return await showModalBottomSheet<T>(
        context: context,
        backgroundColor: AppColors.transparent,
        isScrollControlled: true,
        useSafeArea: true,
        builder: builder,
      );
    } finally {
      _sheetOpen = false;
    }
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
    final generation = ++_reloadGeneration;
    try {
      final results = await Future.wait<Object>([
        SettingsStore.load(),
        LearningStore.load(),
      ]);

      if (!SettingsStore.notifier.value.defaultEnglishToIndonesian) {
        await SettingsStore.update(
          (current) => current.copyWith(defaultEnglishToIndonesian: true),
        );
      }

      // Sinkronkan status paket bahasa offline yang benar-benar ada di HP.
      if (!kIsWeb) {
        try {
          await OfflineAiService.syncDownloadedCodes();
        } catch (error) {
          debugPrint('Gagal menyinkronkan paket bahasa offline: $error');
        }
      }

      // Kegagalan membaca PDF tidak menghalangi pengaturan lain.
      int pdfCount = 0;
      String pdfSize = '0 B';
      bool pdfFailed = false;
      if (!kIsWeb) {
        try {
          pdfCount = await PdfHistoryStore.getCount();
          pdfSize = await PdfHistoryStore.getFormattedStorageSize();
        } catch (error) {
          debugPrint('Gagal membaca penyimpanan PDF: $error');
          pdfFailed = true;
        }
      }

      int quizCount = 0;
      bool quizFailed = false;
      try {
        quizCount = await QuizHistoryStore.getCount();
      } catch (error) {
        debugPrint('Gagal membaca riwayat Quiz: $error');
        quizFailed = true;
      }
      if (!mounted || generation != _reloadGeneration) return;

      setState(() {
        _loadFailed = false;
        _settings = SettingsStore.notifier.value;
        _snapshot = results[1] as LearningSnapshot;
        _pdfCount = pdfCount;
        _pdfStorageSize = pdfSize;
        _pdfStorageFailed = pdfFailed;
        _quizCount = quizCount;
        _quizStorageFailed = quizFailed;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _reloadGeneration) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  String get _pdfStorageLabel {
    if (kIsWeb) return _tr('Tidak tersedia di web', 'Unavailable on web');
    if (_pdfStorageFailed) return _tr('Gagal dimuat', 'Failed to load');
    return _tr(
      '$_pdfCount PDF • $_pdfStorageSize',
      '$_pdfCount PDFs • $_pdfStorageSize',
    );
  }

  bool get _isOfflinePackComplete => _settings.downloadedPackCount >= 2;

  String get _offlinePackSubtitle {
    if (kIsWeb) return _tr('Tidak tersedia di web', 'Unavailable on web');
    if (_isOfflinePackComplete) {
      return _tr(
        'Siap digunakan tanpa internet (~${_settings.downloadedPackSizeMb} MB)',
        'Ready for offline use (~${_settings.downloadedPackSizeMb} MB)',
      );
    }
    return _tr(
      'Bahasa Inggris bawaan aktif • Unduh Bahasa Indonesia',
      'English built-in • Download Indonesian pack',
    );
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
          content: Text(
            message,
            style: TextStyle(
              color: isError
                  ? (_isDark ? colors.background : colors.white)
                  : (_isDark ? colors.ink : colors.white),
            ),
          ),
          backgroundColor: isError
              ? red
              : (_isDark ? colors.border : colors.ink),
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
    if (!mounted || _busy || _loadFailed) return;
    _triggerHaptic();
    setState(() => _busy = true);
    _reloadGeneration++;
    try {
      final saved = await SettingsStore.update(transform);
      if (!mounted) return;
      setState(() => _settings = saved);
      if (feedback != null) _showSnack(feedback);
    } catch (_) {
      if (!mounted) return;
      _showSnack(
        _tr('Gagal menyimpan pengaturan.', 'Failed to save settings.'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _isAudioActive(int session) => mounted && session == _audioSession;
  bool _canTestAudio(int session) =>
      _isAudioActive(session) && _tabVisible && _foreground && _sheetOpen;

  Future<void> _stopTestAudio() async {
    ++_audioSession;
    if (mounted && _speakingTest) setState(() => _speakingTest = false);
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> _playTestAudio(
    double rate, {
    VoidCallback? onStateChanged,
  }) async {
    if (!mounted ||
        _speakingTest ||
        !_tabVisible ||
        !_foreground ||
        !_sheetOpen) {
      return;
    }
    final session = ++_audioSession;
    setState(() => _speakingTest = true);
    onStateChanged?.call();
    try {
      await _tts.stop();
      if (!_canTestAudio(session)) return;
      const language = 'en-US';
      const sampleText = 'Learning new words every day builds confidence.';
      final available = await _tts.isLanguageAvailable(language);
      if (!_canTestAudio(session)) return;
      if (available != true) {
        _showSnack(
          _tr(
            'Bahasa pelafalan belum tersedia di perangkat ini.',
            'Speech language is not available on this device.',
          ),
        );
        return;
      }
      await _tts.setLanguage(language);
      if (!_canTestAudio(session)) return;
      await _tts.setSpeechRate(rate);
      if (!_canTestAudio(session)) return;
      await _tts.setPitch(1.0);
      if (!_canTestAudio(session)) return;
      await _tts.setVolume(1.0);
      if (!_canTestAudio(session)) return;
      await _tts.awaitSpeakCompletion(true);
      if (!_canTestAudio(session)) return;
      await _tts.speak(sampleText);
    } catch (_) {
      if (_isAudioActive(session)) {
        _showSnack(
          _tr(
            'Pelafalan belum dapat diputar pada perangkat ini.',
            'Audio playback is unavailable on this device.',
          ),
        );
      }
    } finally {
      if (_isAudioActive(session)) {
        setState(() => _speakingTest = false);
        onStateChanged?.call();
      }
    }
  }

  // ==========================================
  // PAKET BAHASA OFFLINE (DOWNLOAD / HAPUS)
  // ==========================================

  Future<void> _openOfflinePacksSheet() async {
    if (_busy) return;
    _triggerHaptic();

    // Sinkronkan terlebih dahulu sebelum menampilkan sheet
    if (!kIsWeb) {
      try {
        await OfflineAiService.syncDownloadedCodes();
        if (mounted) {
          setState(() => _settings = SettingsStore.notifier.value);
        }
      } catch (_) {}
    }

    if (!mounted) return;

    final processingCodes = <String>{};

    await _showSettingsSheet<void>(
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final currentSettings = SettingsStore.notifier.value;
            final packs = currentSettings.offlinePacks;
            final installedCount = currentSettings.downloadedPackCount;
            final totalMb = currentSettings.downloadedPackSizeMb;
            final ready = installedCount >= 2;

            Future<void> handlePackAction(OfflineLanguagePack pack) async {
              if (kIsWeb ||
                  pack.code == 'en' ||
                  processingCodes.contains(pack.code)) {
                return;
              }
              _triggerHaptic();

              setSheetState(() => processingCodes.add(pack.code));
              try {
                if (pack.downloaded) {
                  final ok = await OfflineAiService.deleteLanguage(pack.code);
                  if (mounted) {
                    setState(() => _settings = SettingsStore.notifier.value);
                  }
                  if (sheetContext.mounted) setSheetState(() {});
                  _showSnack(
                    ok
                        ? _tr(
                            'Paket ${pack.displayName(currentSettings.appLanguage)} dihapus.',
                            '${pack.displayName(currentSettings.appLanguage)} pack deleted.',
                          )
                        : _tr(
                            'Gagal menghapus paket bahasa.',
                            'Failed to delete language pack.',
                          ),
                    isError: !ok,
                  );
                } else {
                  final wifiOnly = currentSettings.downloadOverWifiOnly;
                  final ok = await OfflineAiService.downloadLanguage(
                    pack.code,
                    wifiOnly: wifiOnly,
                  );
                  if (mounted) {
                    setState(() => _settings = SettingsStore.notifier.value);
                  }
                  if (sheetContext.mounted) setSheetState(() {});

                  if (ok) {
                    _showSnack(
                      _tr(
                        'Paket ${pack.displayName(currentSettings.appLanguage)} berhasil diunduh.',
                        '${pack.displayName(currentSettings.appLanguage)} pack downloaded.',
                      ),
                    );
                  } else {
                    _showSnack(
                      wifiOnly
                          ? _tr(
                              'Gagal mengunduh. Pastikan terhubung Wi-Fi atau matikan opsi "Hanya lewat Wi-Fi".',
                              'Download failed. Connect to Wi-Fi or turn off "Wi-Fi only".',
                            )
                          : _tr(
                              'Gagal mengunduh paket bahasa. Periksa koneksi internet Anda.',
                              'Failed to download language pack. Check your internet connection.',
                            ),
                      isError: true,
                    );
                  }
                }
              } catch (e) {
                debugPrint('Error operasi paket bahasa ${pack.code}: $e');
                _showSnack(
                  _tr(
                    'Terjadi kesalahan saat memproses paket bahasa.',
                    'An error occurred while processing the language pack.',
                  ),
                  isError: true,
                );
              } finally {
                if (sheetContext.mounted) {
                  setSheetState(() => processingCodes.remove(pack.code));
                }
              }
            }

            return _SheetContainer(
              surface: _surface,
              ink: _ink,
              muted: _muted,
              border: _border,
              title: _tr('Paket bahasa offline', 'Offline language packs'),
              subtitle: _tr(
                'Bahasa Inggris sudah tertanam sebagai bahasa dasar. Unduh paket Bahasa Indonesia agar terjemahan teks, scan OCR, dan PDF digital tetap berjalan tanpa internet.',
                'English is built in as the base language. Download the Indonesian pack so text translation, OCR scan, and digital PDF work without internet.',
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
                                color: ready
                                    ? _badgeBg(
                                        AppColors.lightSuccessBackground,
                                        AppColors.darkSuccessBackground,
                                      )
                                    : _badgeBg(
                                        AppColors.lightWarningBackground,
                                        AppColors.darkWarningBackground,
                                      ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                ready
                                    ? Icons.offline_pin_rounded
                                    : Icons.cloud_download_outlined,
                                color: ready ? green : orange,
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
                                      '$installedCount/2 paket terpasang (~$totalMb MB)',
                                      '$installedCount/2 packs installed (~$totalMb MB)',
                                    ),
                                    style: TextStyle(
                                      color: _ink,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    ready
                                        ? _tr(
                                            'Mode Offline siap digunakan tanpa internet',
                                            'Offline Mode is ready to use without internet',
                                          )
                                        : _tr(
                                            'Unduh Bahasa Indonesia agar Mode Offline aktif',
                                            'Download Indonesian to enable Offline Mode',
                                          ),
                                    style: TextStyle(
                                      color: ready ? green : _muted,
                                      fontSize: 12,
                                      fontWeight: ready
                                          ? FontWeight.w600
                                          : FontWeight.w400,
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
                              value: currentSettings.downloadOverWifiOnly,
                              onChanged: processingCodes.isNotEmpty
                                  ? null
                                  : (val) async {
                                      await _updateSetting(
                                        (s) => s.copyWith(
                                          downloadOverWifiOnly: val,
                                        ),
                                      );
                                      if (sheetContext.mounted) {
                                        setSheetState(() {});
                                      }
                                    },
                              activeThumbColor: AppColors.white,
                              activeTrackColor: colors.brandPrimary,
                              inactiveThumbColor: AppColors.white,
                              inactiveTrackColor: _isDark
                                  ? AppColors.darkDisabled
                                  : AppColors.lightBorder,
                              trackOutlineColor: WidgetStateProperty.all(
                                AppColors.transparent,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...packs.map((pack) {
                    final isWorking = processingCodes.contains(pack.code);
                    final isBasePack = pack.code == 'en';

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _surfaceSoft,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: (pack.downloaded || isBasePack)
                                ? green.withValues(alpha: 0.45)
                                : _border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: (pack.downloaded || isBasePack)
                                    ? _badgeBg(
                                        AppColors.lightSuccessBackground,
                                        AppColors.darkSuccessBackground,
                                      )
                                    : _badgeBg(
                                        AppColors.lightSelected,
                                        AppColors.darkSelected,
                                      ),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Text(
                                pack.code.toUpperCase(),
                                style: TextStyle(
                                  color: (pack.downloaded || isBasePack)
                                      ? green
                                      : primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    pack.displayName(
                                      currentSettings.appLanguage,
                                    ),
                                    style: TextStyle(
                                      color: _ink,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isBasePack
                                        ? _tr(
                                            'Bahasa dasar bawaan (tidak perlu diunduh)',
                                            'Built-in base language (no download needed)',
                                          )
                                        : pack.downloaded
                                        ? _tr(
                                            'Terunduh (EN–ID) • ~${pack.sizeMb} MB',
                                            'Downloaded (EN–ID) • ~${pack.sizeMb} MB',
                                          )
                                        : _tr(
                                            'Bundel EN–ID • ~${pack.sizeMb} MB',
                                            'EN–ID bundle • ~${pack.sizeMb} MB',
                                          ),
                                    style: TextStyle(
                                      color: (pack.downloaded || isBasePack)
                                          ? green
                                          : _muted,
                                      fontSize: 12,
                                      fontWeight:
                                          (pack.downloaded || isBasePack)
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (kIsWeb)
                              OutlinedButton(
                                onPressed: null,
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(_tr('Android', 'Android')),
                              )
                            else if (isBasePack)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: _badgeBg(
                                    AppColors.lightSuccessBackground,
                                    AppColors.darkSuccessBackground,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.check_circle_rounded,
                                      color: green,
                                      size: 15,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      _tr('Bawaan', 'Built-in'),
                                      style: TextStyle(
                                        color: green,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else if (pack.downloaded)
                              OutlinedButton.icon(
                                onPressed: isWorking
                                    ? null
                                    : () => handlePackAction(pack),
                                icon: isWorking
                                    ? SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: red,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 16,
                                      ),
                                label: Text(
                                  isWorking
                                      ? _tr('Menghapus...', 'Deleting...')
                                      : _tr('Hapus', 'Delete'),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: red,
                                  side: BorderSide(
                                    color: red.withValues(alpha: 0.45),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              )
                            else
                              ElevatedButton.icon(
                                onPressed: isWorking
                                    ? null
                                    : () => handlePackAction(pack),
                                icon: isWorking
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: AppColors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.download_rounded,
                                        size: 16,
                                      ),
                                label: Text(
                                  isWorking
                                      ? _tr('Mengunduh...', 'Downloading...')
                                      : _tr('Unduh', 'Download'),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: colors.brandPrimary,
                                  foregroundColor: AppColors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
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
  // MODAL: BAHASA APLIKASI (INDONESIA / ENGLISH)
  // ==========================================

  Future<void> _openAppLanguageSheet() async {
    if (_busy) return;
    _triggerHaptic();

    final selected = await _showSettingsSheet<String>(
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
        'Jadwal belum aktif • Notifikasi belum tersedia',
        'Schedule off • Notifications unavailable',
      );
    }

    final daysCount = _settings.reminderDays.length;
    final daysText = daysCount == 7
        ? _tr('Setiap hari', 'Every day')
        : _tr('$daysCount hari/minggu', '$daysCount days/week');
    return '${_settings.formattedReminderTime} • $daysText • ${_tr('Notifikasi belum tersedia', 'Notifications unavailable')}';
  }

  Future<void> _openReminderSheet() async {
    if (_busy) return;
    _triggerHaptic();

    bool enabled = _settings.studyReminderEnabled;
    int hour = _settings.reminderHour;
    int minute = _settings.reminderMinute;
    final days = _settings.reminderDays.toSet();

    final dayLabels = _isEn
        ? const [
            (1, 'Mon'),
            (2, 'Tue'),
            (3, 'Wed'),
            (4, 'Thu'),
            (5, 'Fri'),
            (6, 'Sat'),
            (7, 'Sun'),
          ]
        : const [
            (1, 'Sen'),
            (2, 'Sel'),
            (3, 'Rab'),
            (4, 'Kam'),
            (5, 'Jum'),
            (6, 'Sab'),
            (7, 'Min'),
          ];

    const presets = [
      (7, 0, '07:00'),
      (12, 30, '12:30'),
      (20, 0, '20:00'),
      (21, 30, '21:30'),
    ];

    final saved = await _showSettingsSheet<bool>(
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
                'Jadwal dapat disimpan, tetapi notifikasi belum tersedia.',
                'Schedules can be saved, but notifications are not available yet.',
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
                              AppColors.lightWarningBackground,
                              AppColors.darkWarningBackground,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.notifications_active_rounded,
                            color: orange,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _tr('Simpan jadwal aktif', 'Enable saved schedule'),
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
                          activeThumbColor: AppColors.white,
                          activeTrackColor: colors.brandPrimary,
                          inactiveThumbColor: AppColors.white,
                          inactiveTrackColor: _isDark
                              ? AppColors.darkDisabled
                              : AppColors.lightBorder,
                          trackOutlineColor: WidgetStateProperty.all(
                            AppColors.transparent,
                          ),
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                child: GestureDetector(
                                  onTap: () {
                                    setSheetState(() {
                                      hour = ph;
                                      minute = pm;
                                      enabled = true;
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: active
                                          ? _badgeBg(
                                              AppColors.lightSelected,
                                              AppColors.darkSelected,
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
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
                                      color: selected
                                          ? colors.brandPrimary
                                          : _surface,
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(
                                        color: selected ? primary : _border,
                                      ),
                                    ),
                                    child: Text(
                                      shortLabel,
                                      style: TextStyle(
                                        color: selected
                                            ? AppColors.white
                                            : _muted,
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
                        backgroundColor: colors.brandPrimary,
                        foregroundColor: AppColors.white,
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
              'Jadwal disimpan. Notifikasi belum tersedia.',
              'Schedule saved. Notifications unavailable.',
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
    if (currentGoal != null) {
      _showSnack(
        _tr(
          'Target harianmu sudah dipilih.',
          'Your daily goal is already set.',
        ),
      );
      return;
    }

    final selected = await _showSettingsSheet<int>(
      builder: (sheetContext) {
        return _SheetContainer(
          surface: _surface,
          ink: _ink,
          muted: _muted,
          border: _border,
          title: _tr('Target belajar harian', 'Daily study goal'),
          subtitle: _tr(
            'Pilih target belajar harian satu kali.',
            'Choose your daily vocabulary goal once.',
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
      await LearningStore.chooseGoalOnce(selected);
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
  // MODAL: MODE TERJEMAHAN (ONLINE / OFFLINE / AUTO)
  // ==========================================

  String _modeLabel(TranslationMode mode) => switch (mode) {
    TranslationMode.online => 'Online',
    TranslationMode.offline => 'Offline',
    TranslationMode.automatic => _tr('Otomatis', 'Auto'),
  };

  String _modeSubtitle(TranslationMode mode) => switch (mode) {
    TranslationMode.online => _tr(
      'Server cloud GPU (YOLOv8n, TrOCR, MarianMT)',
      'Cloud GPU server (YOLOv8n, TrOCR, MarianMT)',
    ),
    TranslationMode.offline => _isOfflinePackComplete
        ? _tr(
            'Aktif di perangkat tanpa internet',
            'Active on-device without internet',
          )
        : _tr(
            'Unduh paket Bahasa Indonesia terlebih dahulu',
            'Download Indonesian pack first',
          ),
    TranslationMode.automatic => _tr(
      'Prioritas cloud, otomatis offline saat tanpa sinyal',
      'Cloud first, auto-fallback offline when disconnected',
    ),
  };

  Future<void> _openTranslationModeSheet() async {
    final selected = await _showSettingsSheet<TranslationMode>(
      builder: (sheetContext) => _SheetContainer(
        surface: _surface,
        ink: _ink,
        muted: _muted,
        border: _border,
        title: _tr('Mode terjemahan', 'Translation mode'),
        subtitle: _tr(
          'Pilih bagaimana LastSeen memproses terjemahan teks, scan kamera, dan PDF.',
          'Choose how LastSeen processes text, camera scan, and PDF translation.',
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: TranslationMode.values.map((mode) {
            final description = switch (mode) {
              TranslationMode.online => _tr(
                'Selalu gunakan server cloud GPU (YOLOv8n, TrOCR, MarianMT)',
                'Always use cloud GPU server (YOLOv8n, TrOCR, MarianMT)',
              ),
              TranslationMode.offline => _tr(
                'Proses lokal 100% tanpa internet (wajib unduh paket Bahasa Indonesia)',
                'Process 100% locally without internet (requires Indonesian pack)',
              ),
              TranslationMode.automatic => _tr(
                'Utamakan server cloud, otomatis beralih offline jika tanpa sinyal',
                'Prefer cloud server, automatically switch offline when disconnected',
              ),
            };
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _SheetOptionTile(
                icon: mode == TranslationMode.online
                    ? Icons.cloud_outlined
                    : mode == TranslationMode.offline
                    ? Icons.offline_pin_outlined
                    : Icons.auto_awesome_rounded,
                title: _modeLabel(mode),
                subtitle: description,
                selected: _settings.translationMode == mode,
                surfaceSoft: _surfaceSoft,
                ink: _ink,
                muted: _muted,
                border: _border,
                isDark: _isDark,
                onTap: () => Navigator.of(sheetContext).pop(mode),
              ),
            );
          }).toList(),
        ),
      ),
    );
    if (!mounted || selected == null) return;

    final warning =
        selected == TranslationMode.offline && !_isOfflinePackComplete
        ? _tr(
            'Mode Offline aktif. Unduh paket Bahasa Indonesia terlebih dahulu.',
            'Offline Mode enabled. Download Indonesian pack first.',
          )
        : _tr(
            'Mode terjemahan diubah ke ${_modeLabel(selected)}.',
            'Translation mode changed to ${_modeLabel(selected)}.',
          );

    await _updateSetting(
      (s) => s.copyWith(translationMode: selected),
      feedback: warning,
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

    final savedRate = await _showSettingsSheet<double>(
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
                                style: TextStyle(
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                child: OutlinedButton(
                                  onPressed: () {
                                    setSheetState(() {
                                      tempRate = value;
                                    });
                                  },
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: isClose
                                        ? _badgeBg(
                                            AppColors.lightSelected,
                                            AppColors.darkSelected,
                                          )
                                        : _surface,
                                    foregroundColor: isClose ? primary : _muted,
                                    side: BorderSide(
                                      color: isClose ? primary : _border,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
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
                            backgroundColor: colors.brandPrimary,
                            foregroundColor: AppColors.white,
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
      feedback: _tr('Kecepatan pelafalan diperbarui.', 'Speech rate updated.'),
    );
  }

  // ==========================================
  // MODAL: RINGKASAN DATA LOKAL
  // ==========================================

  void _openStorageSummarySheet() {
    _triggerHaptic();

    _showSettingsSheet<void>(
      builder: (sheetContext) {
        return _SheetContainer(
          surface: _surface,
          ink: _ink,
          muted: _muted,
          border: _border,
          title: _tr('Ringkasan data lokal', 'Local storage summary'),
          subtitle: _tr(
            'Kosakata, riwayat Quiz, salinan PDF, dan paket bahasa offline disimpan secara lokal pada perangkat ini.',
            'Vocabulary, Quiz history, PDF copies, and offline language packs are stored locally on this device.',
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
                      '${_settings.downloadedPackCount}/2 (~${_settings.downloadedPackSizeMb} MB)',
                  valueColor: green,
                ),
                Divider(height: 22, color: _border),
                _summaryRow(
                  label: _tr('Kosakata tersimpan', 'Saved vocabulary'),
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
                  label: _tr('Dokumen PDF lokal', 'Local PDF documents'),
                  value: _pdfStorageLabel,
                ),
                Divider(height: 22, color: _border),
                _summaryRow(
                  label: _tr('Riwayat Quiz', 'Quiz history'),
                  value: _quizStorageFailed
                      ? _tr('Gagal dimuat', 'Failed to load')
                      : _tr('$_quizCount sesi', '$_quizCount sessions'),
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
        _badgeBg(AppColors.lightSelected, AppColors.darkSelected),
        _tr('1. Pindai Teks, Foto & PDF', '1. Scan Text, Photos & PDFs'),
        _tr(
          'Gunakan tab Scan untuk menerjemahkan teks langsung lewat kamera AR, foto galeri, maupun dokumen PDF.',
          'Use the Scan tab to translate live camera AR text, gallery photos, and PDF documents.',
        ),
      ),
      (
        Icons.offline_pin_outlined,
        purple,
        _badgeBg(AppColors.lightInfoBackground, AppColors.darkInfoBackground),
        _tr('2. Mode Online & Offline', '2. Online & Offline Mode'),
        _tr(
          'Unduh paket Bahasa Indonesia di Pengaturan agar terjemahan tetap berjalan otomatis saat tanpa koneksi internet.',
          'Download the Indonesian pack in Settings so translation keeps working even without internet.',
        ),
      ),
      (
        Icons.school_outlined,
        green,
        _badgeBg(
          AppColors.lightSuccessBackground,
          AppColors.darkSuccessBackground,
        ),
        _tr(
          '3. Latih dengan Library & Quiz Offline',
          '3. Practice with Offline Library & Quiz',
        ),
        _tr(
          'Simpan kosakata hasil scan lalu latih lewat Flashcard Review dan Quiz di tab Learn kapan saja tanpa internet.',
          'Save scanned vocabulary and practice with Flashcard Review and Quiz in the Learn tab anytime offline.',
        ),
      ),
    ];

    _showSettingsSheet<void>(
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

    _showSettingsSheet<void>(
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
                  icon: Icons.cloud_done_outlined,
                  title: _tr(
                    'Mode Online (Server GPU Aman)',
                    'Online Mode (Secure GPU Server)',
                  ),
                  description: _tr(
                    'Pada Mode Online, citra dan teks dikirim via HTTPS ke server AI (YOLOv8n, TrOCR, MarianMT) hanya untuk inferensi sementara dan tidak disimpan.',
                    'In Online Mode, images and text are sent over HTTPS to the AI server solely for temporary inference and are never stored.',
                  ),
                  ink: _ink,
                  muted: _muted,
                  badgeBg: _badgeBg(
                    AppColors.lightSuccessBackground,
                    AppColors.darkSuccessBackground,
                  ),
                ),
                const SizedBox(height: 14),
                _PrivacyBullet(
                  icon: Icons.offline_pin_outlined,
                  title: _tr(
                    'Mode Offline & Data Belajar Lokal',
                    'Offline Mode & Local Study Data',
                  ),
                  description: _tr(
                    'Saat Mode Offline aktif, terjemahan, OCR, ekstraksi PDF digital, kosakata, dan Quiz berjalan 100% di dalam perangkat tanpa internet.',
                    'In Offline Mode, translation, OCR, digital PDF extraction, vocabulary, and Quizzes run 100% on-device without internet.',
                  ),
                  ink: _ink,
                  muted: _muted,
                  badgeBg: _badgeBg(
                    AppColors.lightSuccessBackground,
                    AppColors.darkSuccessBackground,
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
    Color confirmColor = AppColors.lightError,
  }) async {
    _triggerHaptic();

    final confirmed = await _showSettingsSheet<bool>(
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
                    foregroundColor:
                        ThemeData.estimateBrightnessForColor(confirmColor) ==
                            Brightness.dark
                        ? AppColors.white
                        : AppColors.darkBackground,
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
      title: _tr('Kembalikan pengaturan awal?', 'Restore default settings?'),
      description: _tr(
        'Profil, tema, bahasa aplikasi, jadwal pengingat, dan kecepatan suara akan dikembalikan ke bawaan. Kosakata dan paket bahasa terunduh tidak dihapus.',
        'Profile, theme, app language, reminder schedule, and voice speed will be reset to defaults. Vocabulary and downloaded language packs remain intact.',
      ),
      confirmLabel: _tr('Reset pengaturan', 'Reset settings'),
      confirmColor: colors.brandPrimary,
    );

    if (!confirmed || !mounted || _busy) return;

    setState(() => _busy = true);
    try {
      await SettingsStore.reset();
      if (!kIsWeb) {
        try {
          await OfflineAiService.syncDownloadedCodes();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _settings = SettingsStore.notifier.value;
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

    if (!confirmed || !mounted || _busy) return;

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

    if (!confirmed || !mounted || _busy) return;

    setState(() => _busy = true);
    try {
      await LearningStore.clearAllWords();
      await _reload();
      _showSnack(
        _tr('Seluruh kosakata berhasil dihapus.', 'All vocabulary deleted.'),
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
  // HAPUS RIWAYAT PDF LOKAL
  // ==========================================

  Future<void> _clearPdfHistory() async {
    if (_busy || kIsWeb) return;
    final confirmed = await _confirmAction(
      title: _tr('Hapus riwayat PDF?', 'Clear PDF history?'),
      description: _tr(
        'Riwayat dan salinan PDF yang dikelola LastSeen akan dibersihkan. Dokumen asli tidak dihapus.',
        'LastSeen PDF history and managed copies will be cleared. Original documents are not deleted.',
      ),
      confirmLabel: _tr('Hapus riwayat', 'Clear history'),
      confirmColor: red,
    );
    if (!mounted || !confirmed || _busy) return;
    setState(() => _busy = true);
    try {
      await PdfHistoryStore.clearHistory();
      final remaining = await PdfHistoryStore.getStorageSize();
      if (!mounted) return;
      await _reload();
      if (!mounted) return;
      _showSnack(
        remaining == 0
            ? _tr('Riwayat PDF dibersihkan.', 'PDF history cleared.')
            : _tr(
                'Riwayat dibersihkan, tetapi sebagian salinan belum terhapus.',
                'History cleared, but some copies could not be deleted.',
              ),
        isError: remaining != 0,
      );
    } catch (error) {
      debugPrint('Gagal membersihkan riwayat PDF: $error');
      _showSnack(
        _tr('Gagal membersihkan riwayat PDF.', 'Failed to clear PDF history.'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearQuizHistory() async {
    if (_busy || _sheetOpen) return;
    final confirmed = await _confirmAction(
      title: _tr('Hapus riwayat Quiz?', 'Clear quiz history?'),
      description: _tr(
        'Seluruh hasil Quiz lokal akan dihapus permanen. Kosakata, target dan streak tidak berubah.',
        'All local quiz results will be permanently deleted. Vocabulary, goals and streak remain unchanged.',
      ),
      confirmLabel: _tr('Hapus riwayat', 'Clear history'),
      confirmColor: red,
    );
    if (!mounted || !confirmed || _busy) return;
    setState(() => _busy = true);
    try {
      await QuizHistoryStore.clearHistory();
      await _reload();
      _showSnack(_tr('Riwayat Quiz dibersihkan.', 'Quiz history cleared.'));
    } catch (error) {
      debugPrint('Gagal menghapus riwayat Quiz: $error');
      _showSnack(
        _tr('Gagal menghapus riwayat Quiz.', 'Failed to clear quiz history.'),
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
    return Column(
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
          style: TextStyle(color: _muted, fontSize: 13),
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
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: colors.brandPrimary.withValues(alpha: _isDark ? 0.30 : 0.22),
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
                  color: AppColors.white.withValues(alpha: 0.10),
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
                  color: AppColors.white.withValues(alpha: 0.06),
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
                        color: AppColors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            color: AppColors.white,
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
                        color: AppColors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ShaderMask(
                            blendMode: BlendMode.srcIn,
                            shaderCallback: (bounds) => LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: _snapshot.streakDays > 0
                                  ? const [
                                      Color(0xFFFFD43B),
                                      Color(0xFFFF9600),
                                      Color(0xFFFF7800),
                                    ]
                                  : _isDark
                                  ? const [
                                      Color(0xFFA1AAC3),
                                      Color(0xFF8993AA),
                                      Color(0xFF69748D),
                                    ]
                                  : const [
                                      Color(0xFFD1D5DB),
                                      Color(0xFFADB5C2),
                                      Color(0xFF929CAD),
                                    ],
                            ).createShader(bounds),
                            child: const Icon(
                              Icons.local_fire_department_rounded,
                              color: AppColors.white,
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _tr(
                              '${_snapshot.streakDays} hari',
                              '${_snapshot.streakDays} days',
                            ),
                            style: const TextStyle(
                              color: AppColors.white,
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
                              color: AppColors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Material(
                      color: AppColors.white,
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
                                : _tr('Lihat', 'View'),
                            style: const TextStyle(
                              color: AppColors.primary,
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
                      _tr('Kata Learn', 'Learn words'),
                    ),
                    const SizedBox(width: 8),
                    _heroStatPill(
                      '${_snapshot.masteredCount}',
                      _tr('Dikuasai', 'Mastered'),
                    ),
                    const SizedBox(width: 8),
                    _heroStatPill(
                      '${_settings.downloadedPackCount}/2',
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
          color: AppColors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.white.withValues(alpha: 0.16)),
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
                  color: AppColors.white,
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
      onTap: _busy || _sheetOpen ? null : onTap,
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
                    style: TextStyle(color: _muted, fontSize: 12, height: 1.35),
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
      onTap: _busy || _sheetOpen ? null : () => onChanged(!value),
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
                    style: TextStyle(color: _muted, fontSize: 12, height: 1.35),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Switch(
              value: value,
              onChanged: _busy || _sheetOpen ? null : onChanged,
              activeThumbColor: AppColors.white,
              activeTrackColor: colors.brandPrimary,
              inactiveThumbColor: AppColors.white,
              inactiveTrackColor: _isDark
                  ? AppColors.darkDisabled
                  : AppColors.lightBorder,
              trackOutlineColor: WidgetStateProperty.all(AppColors.transparent),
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
                  ? Center(child: CircularProgressIndicator(color: primary))
                  : _loadFailed
                  ? Center(
                      child: TextButton.icon(
                        onPressed: () {
                          setState(() => _loading = true);
                          _reload();
                        },
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(
                          _tr(
                            'Gagal memuat data. Coba lagi',
                            'Failed to load. Retry',
                          ),
                        ),
                      ),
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
                              AppColors.lightSuccessBackground,
                              AppColors.darkSuccessBackground,
                            ),
                            title: _tr(
                              'Paket bahasa offline',
                              'Offline language packs',
                            ),
                            subtitle: _offlinePackSubtitle,
                            trailingBadge: _tr(
                              '${_settings.downloadedPackCount}/2 bahasa',
                              '${_settings.downloadedPackCount}/2 packs',
                            ),
                            trailingBadgeColor: _isOfflinePackComplete
                                ? green
                                : orange,
                            trailingBadgeBg: _isOfflinePackComplete
                                ? _badgeBg(
                                    AppColors.lightSuccessBackground,
                                    AppColors.darkSuccessBackground,
                                  )
                                : _badgeBg(
                                    AppColors.lightWarningBackground,
                                    AppColors.darkWarningBackground,
                                  ),
                            onTap: _openOfflinePacksSheet,
                          ),
                          _navigationTile(
                            icon: Icons.translate_rounded,
                            iconColor: primary,
                            iconBg: _badgeBg(
                              AppColors.lightSelected,
                              AppColors.darkSelected,
                            ),
                            title: _tr(
                              'Bahasa terjemahan',
                              'Translation language',
                            ),
                            subtitle: 'English → Indonesia',
                            trailingBadge: 'EN → ID',
                          ),
                          _navigationTile(
                            icon: Icons.public_rounded,
                            iconColor: primary,
                            iconBg: _pillBg,
                            title: _tr('Mode terjemahan', 'Translation mode'),
                            subtitle: _modeSubtitle(_settings.translationMode),
                            trailingBadge: _modeLabel(
                              _settings.translationMode,
                            ),
                            onTap: _openTranslationModeSheet,
                          ),
                          _switchTile(
                            icon: Icons.document_scanner_outlined,
                            iconColor: purple,
                            iconBg: _badgeBg(
                              AppColors.lightInfoBackground,
                              AppColors.darkInfoBackground,
                            ),
                            title: _tr(
                              'Simpan riwayat scan',
                              'Save scan history',
                            ),
                            subtitle: _tr(
                              'Simpan hasil terjemahan ke riwayat lokal perangkat',
                              'Save translation results to local device history',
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
                          _tr(
                            'Tampilan & Bahasa Aplikasi',
                            'Appearance & App Language',
                          ),
                        ),
                        _settingsCard([
                          _switchTile(
                            icon: _isDark
                                ? Icons.dark_mode_rounded
                                : Icons.light_mode_rounded,
                            iconColor: purple,
                            iconBg: _badgeBg(
                              AppColors.lightInfoBackground,
                              AppColors.darkInfoBackground,
                            ),
                            title: _tr('Mode gelap', 'Dark mode'),
                            subtitle:
                                _settings.themePreference ==
                                    AppThemePreference.dark
                                ? _tr('Mode gelap aktif', 'Dark mode active')
                                : _tr('Mode terang aktif', 'Light mode active'),
                            value:
                                _settings.themePreference ==
                                AppThemePreference.dark,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(
                                themePreference: val
                                    ? AppThemePreference.dark
                                    : AppThemePreference.light,
                              ),
                            ),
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
                            trailingBadge: _isEn ? 'English' : 'Indonesia',
                            onTap: _openAppLanguageSheet,
                          ),
                          _switchTile(
                            icon: Icons.vibration_rounded,
                            iconColor: _muted,
                            iconBg: _badgeBg(
                              AppColors.lightBackground,
                              AppColors.darkBorder,
                            ),
                            title: _tr(
                              'Getaran umpan balik',
                              'Haptic feedback',
                            ),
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
                          _tr(
                            'Belajar, Pengingat & Suara',
                            'Study, Reminder & Audio',
                          ),
                        ),
                        _settingsCard([
                          _navigationTile(
                            icon: Icons.notifications_active_outlined,
                            iconColor: orange,
                            iconBg: _badgeBg(
                              AppColors.lightWarningBackground,
                              AppColors.darkWarningBackground,
                            ),
                            title: _tr('Pengingat belajar', 'Study reminder'),
                            subtitle: _reminderSummary(),
                            trailingBadge: _settings.studyReminderEnabled
                                ? _settings.formattedReminderTime
                                : _tr('Mati', 'Off'),
                            trailingBadgeColor: _settings.studyReminderEnabled
                                ? orange
                                : _muted,
                            trailingBadgeBg: _settings.studyReminderEnabled
                                ? _badgeBg(
                                    AppColors.lightWarningBackground,
                                    AppColors.darkWarningBackground,
                                  )
                                : _pillBg,
                            onTap: _openReminderSheet,
                          ),
                          _navigationTile(
                            icon: Icons.flag_rounded,
                            iconColor: primary,
                            iconBg: _badgeBg(
                              AppColors.lightSelected,
                              AppColors.darkSelected,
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
                              AppColors.lightInfoBackground,
                              AppColors.darkInfoBackground,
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
                              'Putar otomatis pada fitur yang mendukung audio',
                              'Play automatically in supported audio features',
                            ),
                            value: _settings.autoPlayAudio,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(autoPlayAudio: val),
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
                              '${_snapshot.savedCount} kata • $_pdfStorageLabel',
                              '${_snapshot.savedCount} words • $_pdfStorageLabel',
                            ),
                            onTap: _openStorageSummarySheet,
                          ),
                          _navigationTile(
                            icon: Icons.tune_rounded,
                            iconColor: primary,
                            iconBg: _badgeBg(
                              AppColors.lightSelected,
                              AppColors.darkSelected,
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
                              AppColors.lightWarningBackground,
                              AppColors.darkWarningBackground,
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
                              AppColors.lightErrorBackground,
                              AppColors.darkErrorBackground,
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
                          _navigationTile(
                            icon: Icons.delete_sweep_outlined,
                            iconColor: red,
                            iconBg: _badgeBg(
                              AppColors.lightErrorBackground,
                              AppColors.darkErrorBackground,
                            ),
                            title: _tr(
                              'Hapus riwayat PDF',
                              'Clear PDF history',
                            ),
                            subtitle: _tr(
                              'Hapus salinan PDF lokal, bukan dokumen asli',
                              'Delete local PDF copies, not original documents',
                            ),
                            isDestructive: true,
                            onTap: kIsWeb ? null : _clearPdfHistory,
                          ),
                          _navigationTile(
                            icon: Icons.history_rounded,
                            iconColor: red,
                            iconBg: colors.errorBackground,
                            title: _tr(
                              'Hapus riwayat Quiz',
                              'Clear quiz history',
                            ),
                            subtitle: _tr(
                              'Hapus hasil Quiz lokal tanpa mengubah progres belajar',
                              'Delete local quiz results without changing study progress',
                            ),
                            isDestructive: true,
                            onTap: _quizStorageFailed || _quizCount > 0
                                ? _clearQuizHistory
                                : null,
                          ),
                        ]),

                        const SizedBox(height: 22),

                        // ==============================
                        // TENTANG LASTSEEN
                        // ==============================
                        _sectionLabel(
                          _tr('Tentang LastSeen', 'About LastSeen'),
                        ),
                        _settingsCard([
                          _navigationTile(
                            icon: Icons.help_outline_rounded,
                            iconColor: purple,
                            iconBg: _badgeBg(
                              AppColors.lightInfoBackground,
                              AppColors.darkInfoBackground,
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
                              AppColors.lightSuccessBackground,
                              AppColors.darkSuccessBackground,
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
                                      AppColors.lightBackground,
                                      AppColors.darkBorder,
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
                style: TextStyle(color: muted, fontSize: 13, height: 1.45),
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
    final colors = context.appColors;
    final primary = colors.primary;
    final selectedBg = isDark
        ? AppColors.darkSelected
        : AppColors.lightSelected;
    final iconBg = isDark ? AppColors.darkSelected : AppColors.lightSelected;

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
                  color: selected ? colors.brandPrimary : iconBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: selected ? AppColors.white : primary,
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
          child: Icon(icon, color: context.appColors.success, size: 20),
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
                style: TextStyle(color: muted, fontSize: 12, height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );
  }
}