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
// Mengikuti Design System Smart Learning:
// - Background #F5F7FD
// - Primary #4664F2 & Purple #704CF7
// - Ink #171C31, Muted #8791AC, Border #E3E8F5
// - Terhubung langsung ke LearningStore & SettingsStore
// ==============================================

class S14Settings extends StatefulWidget {
  const S14Settings({super.key});

  @override
  State<S14Settings> createState() => _S14SettingsState();
}

class _S14SettingsState extends State<S14Settings> with WidgetsBindingObserver {
  // ==========================================
  // DESIGN SYSTEM LASTSEEN
  // ==========================================

  static const Color primary = Color(0xFF4664F2);
  static const Color purple = Color(0xFF704CF7);
  static const Color ink = Color(0xFF171C31);
  static const Color muted = Color(0xFF8791AC);
  static const Color background = Color(0xFFF5F7FD);
  static const Color border = Color(0xFFE3E8F5);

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

  Timer? _reloadTimer;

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
          backgroundColor: isError ? red : ink,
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
      _showSnack('Gagal menyimpan pengaturan.', isError: true);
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

  Future<void> _playTestAudio(double rate, {VoidCallback? onStateChanged}) async {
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
        _showSnack('Bahasa pelafalan belum tersedia di perangkat ini.');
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
        _showSnack('Pelafalan belum dapat diputar pada perangkat ini.');
      }
    } finally {
      if (mounted) {
        setState(() => _speakingTest = false);
        onStateChanged?.call();
      }
    }
  }

  // ==========================================
  // MODAL: TARGET BELAJAR HARIAN
  // ==========================================

  Future<void> _openDailyGoalSheet() async {
    if (_busy) return;
    _triggerHaptic();

    const options = [
      (5, 'Santai', '5 kosakata per hari', Icons.spa_rounded),
      (10, 'Reguler', '10 kosakata per hari', Icons.menu_book_rounded),
      (
        15,
        'Serius',
        '15 kosakata per hari',
        Icons.local_fire_department_rounded,
      ),
      (20, 'Intensif', '20 kosakata per hari', Icons.rocket_launch_rounded),
    ];

    final currentGoal = _snapshot.dailyGoal;

    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _SheetContainer(
          title: 'Target belajar harian',
          subtitle:
              'Sesuaikan ritme belajar kosakata per hari sesuai waktumu.',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: options.map((option) {
              final (value, title, description, icon) = option;
              final active = currentGoal == value;

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: active ? const Color(0xFFE9EEFF) : const Color(0xFFF7F8FF),
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    onTap: () => Navigator.of(sheetContext).pop(value),
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: active ? primary : border,
                          width: active ? 1.5 : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: active
                                  ? primary
                                  : const Color(0xFFE9EEFF),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              icon,
                              color: active ? Colors.white : primary,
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
                                  style: const TextStyle(
                                    color: ink,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  description,
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (active)
                            const Icon(
                              Icons.check_circle_rounded,
                              color: primary,
                              size: 22,
                            )
                          else
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: muted,
                            ),
                        ],
                      ),
                    ),
                  ),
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
      _showSnack('Target harian diperbarui menjadi $selected kata/hari.');
    } catch (_) {
      _showSnack('Gagal memperbarui target belajar.', isError: true);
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
          title: 'Arah bahasa bawaan',
          subtitle:
              'Menentukan bahasa sumber dan tujuan saat memulai terjemahan atau pemindaian.',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetOptionTile(
                icon: Icons.translate_rounded,
                title: 'English → Indonesia',
                subtitle: 'Cocok untuk membaca teks, buku, atau dokumen Inggris',
                selected: _settings.defaultEnglishToIndonesian,
                onTap: () => Navigator.of(sheetContext).pop(true),
              ),
              const SizedBox(height: 10),
              _SheetOptionTile(
                icon: Icons.g_translate_rounded,
                title: 'Indonesia → English',
                subtitle: 'Cocok untuk menyusun kalimat atau terjemahan ke Inggris',
                selected: !_settings.defaultEnglishToIndonesian,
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
          ? 'Arah bahasa: English → Indonesia.'
          : 'Arah bahasa: Indonesia → English.',
    );
  }

  // ==========================================
  // MODAL: KECEPATAN PELAFALAN (TTS)
  // ==========================================

  Future<void> _openSpeechRateSheet() async {
    if (_busy) return;
    _triggerHaptic();

    double tempRate = _settings.ttsSpeechRate;

    const presets = [
      (0.35, 'Lambat', 'Jelas untuk pemula'),
      (0.45, 'Normal', 'Kecepatan alami'),
      (0.58, 'Cepat', 'Ritme percakapan'),
    ];

    final savedRate = await showModalBottomSheet<double>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            String rateDescriptor() {
              if (tempRate <= 0.38) return 'Lambat';
              if (tempRate >= 0.54) return 'Cepat';
              return 'Normal';
            }

            return _SheetContainer(
              title: 'Kecepatan pelafalan',
              subtitle:
                  'Atur tempo suara Text-to-Speech saat mendengarkan kosakata atau hasil scan.',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF7F8FF),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Text(
                              rateDescriptor(),
                              style: const TextStyle(
                                color: ink,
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
                                color: const Color(0xFFE9EEFF),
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
                            inactiveTrackColor: const Color(0xFFDDE3F3),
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
                            final (value, label, _) = preset;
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
                                        ? const Color(0xFFE9EEFF)
                                        : Colors.white,
                                    foregroundColor: isClose ? primary : muted,
                                    side: BorderSide(
                                      color: isClose ? primary : border,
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
                            _speakingTest ? 'Hentikan' : 'Tes suara',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 50),
                            foregroundColor: primary,
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: border),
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
                          child: const Text(
                            'Simpan',
                            style: TextStyle(fontWeight: FontWeight.w800),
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
      feedback: 'Kecepatan pelafalan diperbarui.',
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
          title: 'Ringkasan data lokal',
          subtitle:
              'Seluruh kosakata dan progres belajarmu tersimpan aman di perangkat ini.',
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F8FF),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: border),
            ),
            child: Column(
              children: [
                _summaryRow(
                  label: 'Kosakata Smart Learning',
                  value: '${_snapshot.savedCount} kata',
                  valueColor: primary,
                ),
                const Divider(height: 22, color: border),
                _summaryRow(
                  label: 'Status: Baru / Belajar',
                  value: '${_snapshot.newWordCount} kata',
                ),
                const Divider(height: 22, color: border),
                _summaryRow(
                  label: 'Status: Perlu Review',
                  value: '${_snapshot.reviewCount} kata',
                  valueColor: orange,
                ),
                const Divider(height: 22, color: border),
                _summaryRow(
                  label: 'Status: Dikuasai',
                  value: '${_snapshot.masteredCount} kata',
                  valueColor: green,
                ),
                const Divider(height: 22, color: border),
                _summaryRow(
                  label: 'Kosakata Library',
                  value: '$_libraryCount kata',
                ),
                const Divider(height: 22, color: border),
                _summaryRow(
                  label: 'Streak aktif',
                  value: '${_snapshot.streakDays} hari',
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
    Color valueColor = ink,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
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

    const steps = [
      (
        Icons.document_scanner_outlined,
        primary,
        Color(0xFFE9EEFF),
        '1. Pindai Teks dengan Kamera',
        'Gunakan tab Scan untuk membaca teks bahasa Inggris atau Indonesia secara langsung atau dari foto galeri.',
      ),
      (
        Icons.translate_rounded,
        purple,
        Color(0xFFF0E8FF),
        '2. Terjemahkan & Dengarkan',
        'Simak teks hasil OCR, dengarkan pelafalannya, lalu simpan kata kunci ke koleksi kosakata pribadi.',
      ),
      (
        Icons.school_outlined,
        green,
        Color(0xFFDDF7EB),
        '3. Latih dengan Flashcard & Quiz',
        'Pantau target harian di tab Learn dan ulas kembali kata yang masih sulit secara berkala.',
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _SheetContainer(
          title: 'Cara kerja LastSeen',
          subtitle: 'Alur ringkas Scan • Translate • Learn.',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: steps.map((step) {
              final (icon, fg, bg, title, body) = step;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F8FF),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: border),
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
                              style: const TextStyle(
                                color: ink,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              body,
                              style: const TextStyle(
                                color: muted,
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
          title: 'Privasi & penyimpanan offline',
          subtitle: 'Bagaimana LastSeen menangani foto dan data belajarmu.',
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F8FF),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: border),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PrivacyBullet(
                  icon: Icons.camera_enhance_outlined,
                  title: 'OCR berjalan di perangkat',
                  description:
                      'Pemindaian teks kamera menggunakan Google ML Kit di perangkat dan foto sementara otomatis dibersihkan setelah pemindaian.',
                ),
                SizedBox(height: 14),
                _PrivacyBullet(
                  icon: Icons.storage_rounded,
                  title: 'Data belajar disimpan lokal',
                  description:
                      'Target harian, streak, preferensi, dan daftar kosakata disimpan secara lokal tanpa membutuhkan akun.',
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
          title: title,
          subtitle: description,
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(sheetContext).pop(false),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    foregroundColor: ink,
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Batal',
                    style: TextStyle(fontWeight: FontWeight.w700),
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
      title: 'Kembalikan pengaturan awal?',
      description:
          'Preferensi bahasa, kecepatan suara, dan opsi belajar akan dikembalikan ke nilai bawaan. Kosakata tidak dihapus.',
      confirmLabel: 'Reset pengaturan',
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
      _showSnack('Pengaturan dikembalikan ke bawaan.');
    } catch (_) {
      _showSnack('Gagal mereset pengaturan.', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetProgress() async {
    if (_busy) return;

    final confirmed = await _confirmAction(
      title: 'Reset progres & streak?',
      description:
          'Hitungan kata hari ini dan streak harian akan dimulai ulang dari 0. Koleksi kosakata yang tersimpan tetap aman.',
      confirmLabel: 'Reset progres',
      confirmColor: orange,
    );

    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      await LearningStore.resetProgress();
      await _reload();
      _showSnack('Progres harian dan streak telah direset.');
    } catch (_) {
      _showSnack('Gagal mereset progres belajar.', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearAllVocabulary() async {
    if (_busy) return;

    final confirmed = await _confirmAction(
      title: 'Hapus semua kosakata?',
      description:
          'Seluruh kosakata yang tersimpan di Smart Learning maupun Library akan dihapus permanen dari perangkat ini.',
      confirmLabel: 'Hapus semua',
      confirmColor: red,
    );

    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      await LearningStore.clearAllWords();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_libraryStorageKey);
      await _reload();
      _showSnack('Seluruh kosakata berhasil dihapus.');
    } catch (_) {
      _showSnack('Gagal menghapus kosakata.', isError: true);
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
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pengaturan',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ink,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.9,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Atur target belajar, suara, dan data aplikasimu.',
                style: TextStyle(
                  color: muted,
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
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: ink.withValues(alpha: 0.04),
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
    final goalLabel = goal == null ? 'Belum dipilih' : '$goal kata / hari';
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
            color: primary.withValues(alpha: 0.22),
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
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            color: Colors.white,
                            size: 14,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'PROFIL BELAJAR',
                            style: TextStyle(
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
                            '${_snapshot.streakDays} hari',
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
                          const Text(
                            'Target harian aktif',
                            style: TextStyle(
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
                            goal == null ? 'Pilih' : 'Ubah',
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
                    _heroStatPill('$totalWords Kata', 'Tersimpan'),
                    const SizedBox(width: 8),
                    _heroStatPill('${_snapshot.masteredCount}', 'Dikuasai'),
                    const SizedBox(width: 8),
                    _heroStatPill('${_snapshot.reviewCount}', 'Review'),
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
                  fontSize: 15,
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
        style: const TextStyle(
          color: ink,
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
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Divider(height: 1, color: border),
          ),
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: ink.withValues(alpha: 0.035),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: Material(
          color: Colors.white,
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
                      color: isDestructive ? red : ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: muted,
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
                  color: const Color(0xFFF0F3FC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  trailingBadge,
                  style: const TextStyle(
                    color: primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              color: isDestructive ? red.withValues(alpha: 0.7) : muted,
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
                    style: const TextStyle(
                      color: ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: muted,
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
              inactiveTrackColor: const Color(0xFFD5DCEB),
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
      backgroundColor: background,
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
                        // BELAJAR & KOSAKATA
                        // ==============================
                        _sectionLabel('Belajar & Kosakata'),
                        _settingsCard([
                          _navigationTile(
                            icon: Icons.flag_rounded,
                            iconColor: primary,
                            iconBg: const Color(0xFFE9EEFF),
                            title: 'Target belajar harian',
                            subtitle: goal == null
                                ? 'Pilih jumlah kata yang ingin dipelajari'
                                : 'Saat ini $goal kosakata per hari',
                            trailingBadge: goal == null ? 'Atur' : '$goal kata',
                            onTap: _openDailyGoalSheet,
                          ),
                          _switchTile(
                            icon: Icons.auto_awesome_rounded,
                            iconColor: orange,
                            iconBg: const Color(0xFFFFEFD6),
                            title: 'Prioritas review adaptif',
                            subtitle:
                                'Dahulukan kata yang perlu diulang saat latihan',
                            value: _settings.adaptiveReviewReminder,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(adaptiveReviewReminder: val),
                            ),
                          ),
                          _switchTile(
                            icon: Icons.notes_rounded,
                            iconColor: green,
                            iconBg: const Color(0xFFDDF7EB),
                            title: 'Contoh kalimat di flashcard',
                            subtitle:
                                'Tampilkan konteks kalimat saat membalik kartu',
                            value: _settings.showFlashcardExamples,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(showFlashcardExamples: val),
                            ),
                          ),
                        ]),

                        const SizedBox(height: 22),

                        // ==============================
                        // BAHASA, SUARA & SCAN
                        // ==============================
                        _sectionLabel('Bahasa, Suara & Pemindaian'),
                        _settingsCard([
                          _navigationTile(
                            icon: Icons.translate_rounded,
                            iconColor: primary,
                            iconBg: const Color(0xFFE9EEFF),
                            title: 'Arah bahasa bawaan',
                            subtitle: _settings.languageDirectionLabel,
                            trailingBadge: _settings.defaultEnglishToIndonesian
                                ? 'EN → ID'
                                : 'ID → EN',
                            onTap: _openLanguageSheet,
                          ),
                          _navigationTile(
                            icon: Icons.record_voice_over_rounded,
                            iconColor: purple,
                            iconBg: const Color(0xFFF0E8FF),
                            title: 'Kecepatan pelafalan suara',
                            subtitle:
                                'Sesuaikan tempo Text-to-Speech saat mendengar kata',
                            trailingBadge: _settings.speechRateLabel,
                            onTap: _openSpeechRateSheet,
                          ),
                          _switchTile(
                            icon: Icons.volume_up_rounded,
                            iconColor: cyan,
                            iconBg: const Color(0xFFDFF5F7),
                            title: 'Putar pelafalan otomatis',
                            subtitle:
                                'Bacakan kata secara otomatis saat membuka flashcard',
                            value: _settings.autoPlayAudio,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(autoPlayAudio: val),
                            ),
                          ),
                          _switchTile(
                            icon: Icons.document_scanner_outlined,
                            iconColor: primary,
                            iconBg: const Color(0xFFE9EEFF),
                            title: 'Simpan riwayat scan',
                            subtitle:
                                'Catat hasil teks yang dipindai untuk dipelajari lagi',
                            value: _settings.autoSaveScanHistory,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(autoSaveScanHistory: val),
                            ),
                          ),
                          _switchTile(
                            icon: Icons.vibration_rounded,
                            iconColor: muted,
                            iconBg: const Color(0xFFF0F2FA),
                            title: 'Getaran umpan balik',
                            subtitle:
                                'Sentuhan halus saat mengganti opsi dan latihan',
                            value: _settings.hapticFeedback,
                            onChanged: (val) => _updateSetting(
                              (s) => s.copyWith(hapticFeedback: val),
                            ),
                          ),
                        ]),

                        const SizedBox(height: 22),

                        // ==============================
                        // DATA & PENYIMPANAN
                        // ==============================
                        _sectionLabel('Data & Penyimpanan'),
                        _settingsCard([
                          _navigationTile(
                            icon: Icons.pie_chart_outline_rounded,
                            iconColor: cyan,
                            iconBg: const Color(0xFFDFF5F7),
                            title: 'Ringkasan penyimpanan lokal',
                            subtitle:
                                '${_snapshot.savedCount + _libraryCount} kosakata tersimpan di perangkat',
                            onTap: _openStorageSummarySheet,
                          ),
                          _navigationTile(
                            icon: Icons.tune_rounded,
                            iconColor: primary,
                            iconBg: const Color(0xFFE9EEFF),
                            title: 'Reset pengaturan bawaan',
                            subtitle:
                                'Kembalikan preferensi suara, bahasa, dan tampilan',
                            onTap: _resetSettings,
                          ),
                          _navigationTile(
                            icon: Icons.restart_alt_rounded,
                            iconColor: orange,
                            iconBg: const Color(0xFFFFEFD6),
                            title: 'Reset progres & streak',
                            subtitle:
                                'Mulai ulang hitungan harian tanpa menghapus kosakata',
                            onTap: _resetProgress,
                          ),
                          _navigationTile(
                            icon: Icons.delete_outline_rounded,
                            iconColor: red,
                            iconBg: const Color(0xFFFFECEF),
                            title: 'Hapus semua kosakata',
                            subtitle:
                                'Bersihkan seluruh daftar kosakata tersimpan',
                            isDestructive: true,
                            onTap: _clearAllVocabulary,
                          ),
                        ]),

                        const SizedBox(height: 22),

                        // ==============================
                        // TENTANG LASTSEEN
                        // ==============================
                        _sectionLabel('Tentang LastSeen'),
                        _settingsCard([
                          _navigationTile(
                            icon: Icons.help_outline_rounded,
                            iconColor: purple,
                            iconBg: const Color(0xFFF0E8FF),
                            title: 'Panduan singkat fitur',
                            subtitle:
                                'Pelajari alur Scan, Translate, dan Smart Learning',
                            onTap: _openGuideSheet,
                          ),
                          _navigationTile(
                            icon: Icons.shield_outlined,
                            iconColor: green,
                            iconBg: const Color(0xFFDDF7EB),
                            title: 'Privasi & mode offline',
                            subtitle:
                                'Informasi pemrosesan kamera dan penyimpanan lokal',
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
                                    color: const Color(0xFFF0F2FA),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(
                                    Icons.info_outline_rounded,
                                    color: muted,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Versi aplikasi',
                                        style: TextStyle(
                                          color: ink,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'LastSeen • Scan • Translate • Learn',
                                        style: TextStyle(
                                          color: muted,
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
                                    color: const Color(0xFFF0F2FA),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text(
                                    'v1.0.0',
                                    style: TextStyle(
                                      color: ink,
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
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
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
                    color: const Color(0xFFE2E7F4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF171C31),
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: const TextStyle(
                  color: Color(0xFF8791AC),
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
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const primary = Color(0xFF4664F2);
    const ink = Color(0xFF171C31);
    const muted = Color(0xFF8791AC);
    const border = Color(0xFFE3E8F5);

    return Material(
      color: selected ? const Color(0xFFE9EEFF) : const Color(0xFFF7F8FF),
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
                  color: selected ? primary : const Color(0xFFE9EEFF),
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
                      style: const TextStyle(
                        color: ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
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
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFFDDF7EB),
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
                style: const TextStyle(
                  color: Color(0xFF171C31),
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: const TextStyle(
                  color: Color(0xFF8791AC),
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
