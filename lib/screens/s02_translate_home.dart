import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter/services.dart';

import '../nav.dart';
import '../theme/theme_extensions.dart';
import '../services/settings_store.dart';
import '../services/learning_store.dart';
import '../widgets/app_widgets.dart';
import 's06_import_document.dart';
import 's09_quiz_setup.dart';

// ==========================================
// LASTSEEN - TRANSLATE HOME
//
// Light Mode & Dark Mode
//
// Perbaikan:
// - Arah bahasa English ke Indonesia.
// - Salin hasil terjemahan.
// - Hapus satu riwayat terjemahan.
// - Hapus seluruh riwayat terjemahan.
// - Konfirmasi penghapusan riwayat.
// - Pengelolaan lifecycle audio.
// - Tidak menggunakan data dummy.
//
// Integrasi model dilakukan melalui
// parameter translator.
//
// Desain utama tetap dipertahankan.
// ==========================================

typedef TranslateText = Future<String> Function(
  String text,
  String sourceCode,
  String targetCode,
);

class S02TranslateHome extends StatefulWidget {
  // Hubungkan fungsi model asli melalui parameter ini.
  final TranslateText? translator;

  final String? initialText;

  const S02TranslateHome({super.key, this.initialText, this.translator});

  @override
  State<S02TranslateHome> createState() => _S02TranslateHomeState();
}

class _S02TranslateHomeState extends State<S02TranslateHome>
    with WidgetsBindingObserver {
  // ==========================================
  // WARNA DARI TEMA TERPUSAT
  // ==========================================

  AppThemeColors get colors => context.appColors;

  // ==========================================
  // CONTROLLER
  // ==========================================

  late final TextEditingController _textController;

  final FlutterTts _tts = FlutterTts();

  // ==========================================
  // ARAH BAHASA
  //
  // Mengikuti cakupan penerjemahan SRS:
  // English -> Indonesia.
  // ==========================================

  static const String _sourceLanguage = 'English';

  static const String _targetLanguage = 'Indonesia';

  static const String _sourceCode = 'en';

  static const String _targetCode = 'id';

  // ==========================================
  // STATE
  // ==========================================

  bool _translating = false;

  bool _translated = false;

  bool _audioLoading = false;

  bool _audioPlaying = false;

  bool _saved = false;

  bool _saving = false;

  bool _visible = true;

  bool _foreground = true;

  bool _historyOpen = false;

  String? _error;

  String _result = '';

  int _request = 0;

  int _speech = 0;

  int _savedCheck = 0;

  // ==========================================
  // RIWAYAT TERJEMAHAN
  //
  // Maksimal 50 hasil terjemahan asli.
  //
  // Untuk tahap frontend, riwayat masih
  // disimpan selama sesi halaman berlangsung.
  //
  // Tidak memasukkan data dummy.
  // ==========================================

  final List<_TranslationEntry> _history = [];

  // ==========================================
  // LIFECYCLE
  // ==========================================

  @override
  void initState() {
    super.initState();

    _textController = TextEditingController(text: widget.initialText);

    LearningStore.changes.addListener(_refreshSaved);

    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _visible = TickerMode.of(context);

    if (!_visible) {
      unawaited(_stopAudio());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;

    if (!_foreground) {
      unawaited(_stopAudio());
    }
  }

  @override
  void dispose() {
    LearningStore.changes.removeListener(_refreshSaved);

    WidgetsBinding.instance.removeObserver(this);

    _request++;

    _speech++;

    _savedCheck++;

    unawaited(_tts.stop().then<void>((_) {}, onError: (Object _) {}));

    _textController.dispose();

    super.dispose();
  }

  // ==========================================
  // RESET HASIL TERJEMAHAN
  //
  // Digunakan ketika:
  // - Pengguna mengubah teks.
  // - Pengguna menempelkan teks.
  // - Pengguna menghapus teks.
  // - Pengguna membuka riwayat.
  // - Memulai terjemahan baru.
  //
  // Request lama tidak diperbolehkan
  // memperbarui hasil terjemahan baru.
  // ==========================================

  void _invalidate() {
    _request++;

    _savedCheck++;

    unawaited(_stopAudio());

    setState(() {
      _translated = false;

      _translating = false;

      _saved = false;

      _result = '';

      _error = null;
    });
  }

  // ==========================================
  // TRANSLATE
  //
  // Menggunakan callback penerjemah asli.
  //
  // Tidak menghasilkan terjemahan dummy.
  // ==========================================

  Future<void> _translate() async {
    if (_translating || _saving) return;

    final input = _textController.text.trim();

    _invalidate();

    // ========================================
    // VALIDASI INPUT
    // ========================================

    if (input.isEmpty) {
      setState(() {
        _error = 'Tulis atau tempel teks terlebih dahulu.';
      });

      return;
    }

    // ========================================
    // VALIDASI MODEL
    // ========================================

    final translator = widget.translator;

    if (translator == null) {
      setState(() {
        _error = 'Model penerjemahan belum terhubung.';
      });

      return;
    }

    final request = ++_request;

    setState(() {
      _translating = true;
    });

    try {
      // ======================================
      // HAPTIC FEEDBACK
      // ======================================

      if (SettingsStore.notifier.value.hapticFeedback) {
        try {
          await HapticFeedback.selectionClick();
        } catch (_) {
          // Kegagalan haptic tidak boleh
          // menggagalkan proses terjemahan.
        }
      }

      if (!mounted || request != _request) {
        return;
      }

      // ======================================
      // PROSES TERJEMAHAN ASLI
      // ======================================

      final result = (await translator(input, _sourceCode, _targetCode)).trim();

      if (!mounted || request != _request) {
        return;
      }

      if (result.isEmpty) {
        throw StateError('Hasil terjemahan kosong.');
      }

      setState(() {
        _result = result;

        _translated = true;

        // ====================================
        // MENCEGAH DUPLIKASI RIWAYAT
        // ====================================

        _history.removeWhere(
          (entry) => entry.original == input && entry.translation == result,
        );

        _history.insert(0, _TranslationEntry(input, result));

        // ====================================
        // BATAS RIWAYAT SESI
        // ====================================

        if (_history.length > 50) {
          _history.removeLast();
        }
      });

      // ======================================
      // PERIKSA STATUS KOSAKATA
      // ======================================

      await _refreshSaved();

      // ======================================
      // AUTOPLAY AUDIO
      //
      // Hanya berjalan jika halaman masih
      // aktif dan aplikasi berada di foreground.
      // ======================================

      if (mounted &&
          request == _request &&
          _canPlayAudio &&
          SettingsStore.notifier.value.autoPlayAudio) {
        unawaited(_toggleAudio());
      }
    } catch (error) {
      debugPrint('Gagal menerjemahkan teks: $error');

      if (mounted && request == _request) {
        setState(() {
          _error = 'Terjemahan gagal. Silakan coba lagi.';
        });
      }
    } finally {
      if (mounted && request == _request) {
        setState(() {
          _translating = false;
        });
      }
    }
  }

  // ==========================================
  // VALIDASI KONDISI AUDIO
  //
  // Audio hanya berjalan ketika:
  // - Widget masih aktif.
  // - Tab Translate sedang terlihat.
  // - Aplikasi berada di foreground.
  // - Halaman tidak tertutup route lain.
  // ==========================================

  bool get _canPlayAudio {
    if (!mounted || !_visible || !_foreground || _historyOpen) {
      return false;
    }

    return ModalRoute.of(context)?.isCurrent ?? true;
  }

  bool _isSpeechActive(int speech) {
    return mounted && speech == _speech && _canPlayAudio;
  }

  // ==========================================
  // STOP AUDIO
  // ==========================================

  Future<void> _stopAudio() async {
    _speech++;

    if (mounted && (_audioLoading || _audioPlaying)) {
      setState(() {
        _audioLoading = false;

        _audioPlaying = false;
      });
    }

    try {
      await _tts.stop();
    } catch (error) {
      debugPrint('Gagal menghentikan audio: $error');
    }
  }

  // ==========================================
  // TEXT TO SPEECH
  //
  // Menggunakan pelafalan Bahasa Indonesia.
  //
  // Setiap proses asynchronous diperiksa
  // agar sesi audio lama tidak mengganggu
  // sesi audio yang lebih baru.
  //
  // Kecepatan mengikuti SettingsStore.
  // ==========================================

  Future<void> _toggleAudio() async {
    if (_audioPlaying || _audioLoading) {
      await _stopAudio();

      return;
    }

    if (!_translated || !_canPlayAudio) {
      return;
    }

    final text = _result.trim();

    if (text.isEmpty) return;

    final speech = ++_speech;

    setState(() {
      _audioLoading = true;
    });

    try {
      await _tts.stop();

      if (!_isSpeechActive(speech)) {
        return;
      }

      final available = await _tts.isLanguageAvailable('id-ID');

      if (!_isSpeechActive(speech)) {
        return;
      }

      if (available != true) {
        throw StateError('Bahasa suara belum tersedia.');
      }

      await _tts.setLanguage('id-ID');

      if (!_isSpeechActive(speech)) {
        return;
      }

      await _tts.setSpeechRate(SettingsStore.notifier.value.ttsSpeechRate);

      if (!_isSpeechActive(speech)) {
        return;
      }

      await _tts.setVolume(1.0);

      if (!_isSpeechActive(speech)) {
        return;
      }

      await _tts.setPitch(1.0);

      if (!_isSpeechActive(speech)) {
        return;
      }

      await _tts.awaitSpeakCompletion(true);

      if (!_isSpeechActive(speech)) {
        return;
      }

      setState(() {
        _audioLoading = false;

        _audioPlaying = true;
      });

      await _tts.speak(text);
    } catch (error) {
      debugPrint('Gagal memutar pelafalan: $error');

      if (_isSpeechActive(speech)) {
        _message('Pelafalan tidak dapat diputar.');
      }
    } finally {
      if (mounted && speech == _speech) {
        setState(() {
          _audioLoading = false;

          _audioPlaying = false;
        });
      }
    }
  }

  // ==========================================
  // SNACKBAR
  // ==========================================

  void _message(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // ==========================================
  // NORMALISASI TEKS
  // ==========================================

  String _normalize(String text) {
    return text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  // ==========================================
  // PERIKSA KOSAKATA TERSIMPAN
  //
  // Menggunakan LearningStore sebagai
  // sumber data kosakata.
  // ==========================================

  Future<void> _refreshSaved() async {
    if (!mounted || !_translated) {
      return;
    }

    final generation = ++_savedCheck;

    final word = _textController.text.trim();

    final meaning = _result;

    try {
      final snapshot = await LearningStore.load();

      if (!mounted || generation != _savedCheck) {
        return;
      }

      setState(() {
        _saved = snapshot.words.any(
          (item) =>
              _normalize(item.word) == _normalize(word) &&
              _normalize(item.meaning) == _normalize(meaning),
        );
      });
    } catch (error) {
      debugPrint('Gagal memeriksa kosakata: $error');

      // LearningStore tetap melakukan
      // pemeriksaan duplikasi saat menyimpan.
    }
  }

  // ==========================================
  // SIMPAN HASIL KE LIBRARY
  // ==========================================

  Future<void> _saveResult() async {
    if (_saving || !_translated || _saved) {
      return;
    }

    final word = _textController.text.trim();

    final meaning = _result.trim();

    if (word.isEmpty || meaning.isEmpty) {
      return;
    }

    final request = _request;

    setState(() {
      _saving = true;
    });

    try {
      await LearningStore.addWord(word: word, meaning: meaning);

      if (!mounted) return;

      if (request == _request) {
        setState(() {
          _saved = true;
        });

        await _refreshSaved();
      }

      _message('Terjemahan disimpan ke Library.');
    } catch (error) {
      debugPrint('Gagal menyimpan terjemahan: $error');

      if (!mounted) return;

      if (request == _request) {
        await _refreshSaved();

        if (!mounted || request != _request) {
          return;
        }

        _message(
          _saved
              ? 'Terjemahan sudah tersimpan.'
              : 'Gagal menyimpan terjemahan.',
        );
      } else {
        _message('Gagal menyimpan terjemahan.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  // ==========================================
  // SALIN HASIL TERJEMAHAN
  //
  // Menyalin hasil asli ke clipboard.
  //
  // Tidak menyalin pesan error maupun
  // placeholder.
  // ==========================================

  Future<void> _copyResult() async {
    if (!_translated) return;

    final text = _result.trim();

    if (text.isEmpty) return;

    await _copyTranslation(text);
  }

  // ==========================================
  // SALIN TEKS TERJEMAHAN
  //
  // Digunakan oleh hasil terjemahan
  // dan daftar riwayat.
  // ==========================================

  Future<void> _copyTranslation(String text) async {
    if (text.trim().isEmpty) return;

    try {
      await Clipboard.setData(ClipboardData(text: text));

      if (!mounted) return;

      _message('Terjemahan berhasil disalin.');
    } catch (error) {
      debugPrint('Gagal menyalin terjemahan: $error');

      _message('Terjemahan gagal disalin.');
    }
  }

  // ==========================================
  // TEMPEL TEKS
  // ==========================================

  Future<void> _pasteText() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);

      if (!mounted) return;

      final pastedText = data?.text;

      if (pastedText == null || pastedText.trim().isEmpty) {
        _message('Tidak ada teks di clipboard.');

        return;
      }

      _textController.text = pastedText;

      _invalidate();
    } catch (error) {
      debugPrint('Gagal menempelkan teks: $error');

      _message('Teks gagal ditempel.');
    }
  }

  // ==========================================
  // KONFIRMASI HAPUS RIWAYAT
  //
  // Digunakan untuk menghapus satu riwayat
  // atau seluruh riwayat terjemahan sesi.
  //
  // Tidak menghapus kosakata Library.
  // Tidak menghapus dokumen PDF.
  // ==========================================

  Future<bool> _confirmDeleteHistory(
    BuildContext dialogContext, {
    required bool all,
  }) async {
    final confirmed = await showDialog<bool>(
      context: dialogContext,
      builder: (context) {
        final dialogColors = context.appColors;

        return AlertDialog(
          backgroundColor: dialogColors.surface,
          surfaceTintColor: dialogColors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25),
          ),
          title: Text(
            all ? 'Hapus semua riwayat?' : 'Hapus riwayat?',
            style: TextStyle(
              color: dialogColors.ink,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Text(
            all
                ? 'Seluruh riwayat terjemahan pada '
                      'sesi ini akan dihapus. '
                      'Kosakata yang sudah disimpan '
                      'ke Library tidak akan terhapus.'
                : 'Riwayat terjemahan ini akan '
                      'dihapus dari daftar.',
            style: TextStyle(
              color: dialogColors.muted,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },
              child: Text('Batal', style: TextStyle(color: dialogColors.muted)),
            ),

            ElevatedButton(
              onPressed: () {
                Navigator.pop(context, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: dialogColors.error,
                foregroundColor: dialogColors.white,
              ),
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );

    return confirmed == true;
  }

  // ==========================================
  // HAPUS SATU RIWAYAT
  // ==========================================

  Future<void> _deleteHistoryEntry(
    _TranslationEntry entry,
    BuildContext sheetContext,
    StateSetter updateSheet,
  ) async {
    final confirmed = await _confirmDeleteHistory(sheetContext, all: false);

    if (!confirmed || !mounted || !sheetContext.mounted) {
      return;
    }

    setState(() {
      _history.remove(entry);
    });

    // Memperbarui tampilan bottom sheet
    // tanpa harus menutup dan membukanya lagi.

    updateSheet(() {});

    _message('Riwayat berhasil dihapus.');
  }

  // ==========================================
  // HAPUS SELURUH RIWAYAT
  // ==========================================

  Future<void> _clearHistory(
    BuildContext sheetContext,
    StateSetter updateSheet,
  ) async {
    if (_history.isEmpty) return;

    final confirmed = await _confirmDeleteHistory(sheetContext, all: true);

    if (!confirmed || !mounted || !sheetContext.mounted) {
      return;
    }

    setState(() {
      _history.clear();
    });

    updateSheet(() {});

    _message('Seluruh riwayat berhasil dihapus.');
  }

  // ==========================================
  // HALAMAN UTAMA
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 26),

                      _buildHeader(),

                      const SizedBox(height: 32),

                      Text(
                        'Mau terjemahin apa hari ini?',
                        style: TextStyle(
                          color: colors.ink,
                          fontSize: 32,
                          height: 1.16,
                          letterSpacing: -0.7,
                          fontWeight: FontWeight.w700,
                        ),
                      ),

                      const SizedBox(height: 22),

                      // PILIHAN BAHASA
                      _buildLanguageSelector(),

                      const SizedBox(height: 20),

                      // INPUT TERJEMAHAN
                      _buildTranslationInput(),

                      if (_translating) ...[
                        const SizedBox(height: 14),

                        const StateBanner(
                          kind: StateKind.loading,
                          text: 'Memproses terjemahan...',
                        ),
                      ],

                      if (_error != null) ...[
                        const SizedBox(height: 14),

                        StateBanner(
                          kind: StateKind.error,
                          text: _error!,
                          onAction: () {
                            setState(() {
                              _error = null;
                            });
                          },
                        ),
                      ],

                      if (_translated) ...[
                        const SizedBox(height: 16),

                        _buildTranslationResult(),
                      ],

                      const SizedBox(height: 20),

                      // KARTU SCAN DAN PDF
                      _buildQuickActions(),

                      const SizedBox(height: 25),

                      // RIWAYAT
                      _buildRecentSection(),

                      const SizedBox(height: 26),
                    ],
                  ),
                ),
              ),
            ),

            // ==================================
            // PERBAIKAN BOTTOM NAVIGATION GANDA
            // ==================================
            // Jika berada dalam MainTabShell,
            // halaman Translate tidak membuat
            // navigasi bawah tambahan.
            if (!MainTabShell.isEmbedded(context)) _buildBottomNavigation(),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // HEADER LASTSEEN
  // ==========================================

  Widget _buildHeader() {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Image.asset(
            'assets/Logo/logo.png',
            width: 44,
            height: 44,
            fit: BoxFit.cover,
          ),
        ),

        const SizedBox(width: 13),

        Text(
          'LastSeen',
          style: TextStyle(
            color: colors.ink,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  // ==========================================
  // PILIHAN BAHASA TANPA IKON TUKAR
  //
  // English -> Indonesia.
  //
  // Desain kartu tetap dipertahankan.
  // Bahasa tidak dapat ditukar karena
  // mengikuti cakupan penerjemahan SRS.
  // ==========================================

  Widget _buildLanguageSelector() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _languageCard(label: 'Dari', language: _sourceLanguage),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: _languageCard(label: 'Ke', language: _targetLanguage),
        ),
      ],
    );
  }

  // ==========================================
  // KARTU BAHASA RESPONSIF
  // ==========================================

  Widget _languageCard({required String label, required String language}) {
    return Semantics(
      label: '$label $language',
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 76),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: colors.border, width: 1.4),
          borderRadius: BorderRadius.circular(17),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 12, color: colors.muted)),

            const SizedBox(height: 6),

            Row(
              mainAxisSize: MainAxisSize.max,
              children: [
                Expanded(
                  child: Text(
                    language,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: colors.ink,
                    ),
                  ),
                ),

                const SizedBox(width: 4),

                Tooltip(
                  message:
                      'Arah bahasa tetap English '
                      'ke Indonesia',
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 18,
                    color: colors.muted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // KOTAK INPUT TERJEMAHAN
  // ==========================================

  Widget _buildTranslationInput() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: colors.border, width: 1.3),
      ),
      child: Column(
        children: [
          TextField(
            controller: _textController,
            minLines: 3,
            maxLines: 4,
            style: TextStyle(color: colors.ink, fontSize: 16, height: 1.5),
            decoration: InputDecoration(
              filled: false,
              border: InputBorder.none,
              isDense: true,
              hintText:
                  'Tulis atau tempel teks '
                  'yang ingin diterjemahkan...',
              hintStyle: TextStyle(
                color: colors.muted,
                fontSize: 16,
                height: 1.5,
              ),
            ),
            onChanged: (_) {
              _invalidate();
            },
          ),

          const SizedBox(height: 15),

          Row(
            children: [
              _circleButton(
                icon: Icons.content_paste_rounded,
                tooltip: 'Tempel teks',
                onTap: _pasteText,
              ),

              const SizedBox(width: 9),

              _circleButton(
                icon: Icons.close_rounded,
                tooltip: 'Hapus teks',
                onTap: () {
                  _textController.clear();

                  _invalidate();
                },
              ),

              const SizedBox(width: 10),

              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _translating || _saving ? null : _translate,
                    icon: _translating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 17),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _translating ? 'Memproses' : 'Terjemahkan',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.brandPrimary,
                      foregroundColor: colors.white,
                      disabledBackgroundColor: colors.disabled,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TOMBOL BULAT
  // ==========================================

  Widget _circleButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: colors.selected,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 43,
            height: 43,
            child: Icon(icon, color: colors.primary, size: 19),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // HASIL TERJEMAHAN
  //
  // Penambahan tombol salin tanpa mengubah
  // desain kartu hasil terjemahan.
  // ==========================================

  Widget _buildTranslationResult() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.selected,
        borderRadius: BorderRadius.circular(21),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hasil terjemahan',
            style: TextStyle(
              color: colors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),

          const SizedBox(height: 8),

          SelectableText(
            _result,
            style: TextStyle(
              color: colors.primary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),

          const SizedBox(height: 15),

          // LayoutBuilder menjaga agar tombol
          // tidak mengalami overflow pada
          // perangkat dengan layar kecil.
          LayoutBuilder(
            builder: (context, constraints) {
              final audioButton = IconButton.filled(
                tooltip: _audioPlaying || _audioLoading
                    ? 'Hentikan audio'
                    : 'Dengarkan terjemahan',
                style: IconButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: colors.white,
                ),
                onPressed: _toggleAudio,
                icon: Icon(
                  _audioLoading
                      ? Icons.hourglass_empty
                      : _audioPlaying
                      ? Icons.stop_rounded
                      : Icons.volume_up_rounded,
                ),
              );

              final saveButton = IconButton.filledTonal(
                tooltip: _saved ? 'Sudah tersimpan' : 'Simpan ke Library',
                onPressed: _saving || _saved ? null : _saveResult,
                icon: Icon(
                  _saved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: colors.primary,
                ),
              );

              // ==============================
              // TOMBOL SALIN HASIL
              // ==============================

              final copyButton = IconButton.filledTonal(
                tooltip: 'Salin terjemahan',
                onPressed: _copyResult,
                icon: Icon(Icons.copy_rounded, color: colors.primary),
              );

              final quizButton = TextButton.icon(
                onPressed: () {
                  unawaited(_stopAudio());

                  pushScreen(context, const S09QuizSetup());
                },
                icon: const Icon(Icons.quiz_outlined, size: 19),
                label: const Text('Coba Quiz'),
                style: TextButton.styleFrom(foregroundColor: colors.primary),
              );

              // ==============================
              // LAYAR KECIL
              // ==============================

              if (constraints.maxWidth < 310) {
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [audioButton, saveButton, copyButton, quizButton],
                );
              }

              // ==============================
              // LAYAR NORMAL
              // ==============================

              return Row(
                children: [
                  audioButton,

                  const SizedBox(width: 10),

                  saveButton,

                  const SizedBox(width: 10),

                  copyButton,

                  const Spacer(),

                  Flexible(
                    child: FittedBox(fit: BoxFit.scaleDown, child: quizButton),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ==========================================
  // KARTU SCAN DAN PDF
  // ==========================================

  Widget _buildQuickActions() {
    return Row(
      children: [
        Expanded(
          child: _quickActionCard(
            title: 'Scan',
            subtitle: 'Arahkan kamera',
            icon: Icons.document_scanner_outlined,
            dark: true,
            onTap: () {
              unawaited(_stopAudio());

              openTab(context, 1);
            },
          ),
        ),

        const SizedBox(width: 14),

        Expanded(
          child: _quickActionCard(
            title: 'PDF',
            subtitle: 'Pilih dokumen',
            icon: Icons.picture_as_pdf_outlined,
            dark: false,
            onTap: () {
              unawaited(_stopAudio());

              pushScreen(context, const S06ImportDocument());
            },
          ),
        ),
      ],
    );
  }

  Widget _quickActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool dark,
    required VoidCallback onTap,
  }) {
    return Material(
      color: dark ? AppThemeColors.dark.surface : colors.selected,
      borderRadius: BorderRadius.circular(25),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(25),
        child: Container(
          height: 154,
          padding: const EdgeInsets.all(19),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 45,
                height: 45,
                decoration: BoxDecoration(
                  color: dark ? colors.brandPrimary : colors.surface,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  icon,
                  color: dark ? colors.white : colors.primary,
                  size: 24,
                ),
              ),

              const Spacer(),

              Text(
                title,
                style: TextStyle(
                  color: dark ? colors.white : colors.ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),

              const SizedBox(height: 3),

              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: dark ? AppThemeColors.dark.muted : colors.muted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // RIWAYAT TERAKHIR
  //
  // Menampilkan dua hasil terjemahan terbaru.
  //
  // Pengelolaan riwayat lengkap melalui
  // tombol Lihat semua.
  // ==========================================

  Widget _buildRecentSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Terakhir',
              style: TextStyle(
                color: colors.ink,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),

            const Spacer(),

            TextButton(
              onPressed: _showHistory,
              child: Text(
                'Lihat semua',
                style: TextStyle(color: colors.primary, fontSize: 14),
              ),
            ),
          ],
        ),

        const SizedBox(height: 5),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(23),
            border: Border.all(color: colors.border, width: 1.3),
          ),
          child: Column(
            children: [
              if (_history.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 17),
                  child: Text(
                    'Belum ada riwayat terjemahan.',
                    style: TextStyle(color: colors.muted),
                  ),
                )
              else
                for (final entry in _history.take(2)) _recentItem(entry),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // MEMBUKA HASIL RIWAYAT
  //
  // Memuat kembali teks dan hasil asli
  // tanpa menerjemahkan ulang.
  // ==========================================

  void _openHistoryEntry(_TranslationEntry entry, {VoidCallback? close}) {
    _invalidate();

    _textController.text = entry.original;

    setState(() {
      _result = entry.translation;

      _translated = true;
    });

    unawaited(_refreshSaved());

    close?.call();
  }

  // ==========================================
  // ITEM RIWAYAT
  // ==========================================

  Widget _recentItem(_TranslationEntry entry, {VoidCallback? close}) {
    final original = entry.original;

    final translation = entry.translation;

    return InkWell(
      onTap: () {
        _openHistoryEntry(entry, close: close);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 17),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                original,
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                translation,
                style: TextStyle(color: colors.muted, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // ITEM RIWAYAT LENGKAP
  //
  // Tombol salin dan hapus hanya ditampilkan
  // pada halaman Lihat semua agar tampilan
  // utama tidak menjadi terlalu ramai.
  // ==========================================

  Widget _buildHistoryItem(
    _TranslationEntry entry,
    BuildContext sheetContext,
    StateSetter updateSheet,
  ) {
    final sheetColors = sheetContext.appColors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: sheetColors.background,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: sheetColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: _recentItem(
              entry,
              close: () {
                Navigator.pop(sheetContext);
              },
            ),
          ),

          const SizedBox(width: 6),

          // SALIN RIWAYAT TERJEMAHAN
          IconButton(
            tooltip: 'Salin terjemahan',
            onPressed: () {
              _copyTranslation(entry.translation);
            },
            icon: Icon(
              Icons.copy_rounded,
              color: sheetColors.primary,
              size: 20,
            ),
          ),

          // HAPUS SATU RIWAYAT
          IconButton(
            tooltip: 'Hapus riwayat',
            onPressed: () {
              _deleteHistoryEntry(entry, sheetContext, updateSheet);
            },
            icon: Icon(
              Icons.delete_outline_rounded,
              color: sheetColors.error,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // RIWAYAT SESI
  //
  // Penambahan:
  // - Salin hasil riwayat.
  // - Hapus satu riwayat.
  // - Hapus semua riwayat.
  // - Konfirmasi penghapusan.
  // - Empty state.
  //
  // StatefulBuilder digunakan agar perubahan
  // riwayat langsung terlihat di bottom sheet.
  // ==========================================

  Future<void> _showHistory() async {
    if (_historyOpen) return;

    _historyOpen = true;

    try {
      await _stopAudio();

      if (!mounted) return;

      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: colors.surface,
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (context, updateSheet) {
              final sheetColors = context.appColors;

              return SafeArea(
                top: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.75,
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                    children: [
                      // ========================
                      // HEADER RIWAYAT
                      // ========================

                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Riwayat terjemahan',
                              style: TextStyle(
                                color: sheetColors.ink,
                                fontSize: 21,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),

                          IconButton(
                            tooltip: 'Tutup',
                            onPressed: () {
                              Navigator.pop(sheetContext);
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              color: sheetColors.muted,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 6),

                      Text(
                        '${_history.length} '
                        'riwayat pada sesi ini',
                        style: TextStyle(
                          color: sheetColors.muted,
                          fontSize: 12,
                        ),
                      ),

                      const SizedBox(height: 12),

                      // ========================
                      // HAPUS SEMUA RIWAYAT
                      // ========================
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: _history.isEmpty
                              ? null
                              : () {
                                  _clearHistory(sheetContext, updateSheet);
                                },
                          icon: const Icon(
                            Icons.delete_sweep_outlined,
                            size: 20,
                          ),
                          label: const Text('Hapus semua'),
                          style: TextButton.styleFrom(
                            foregroundColor: sheetColors.error,
                            disabledForegroundColor: sheetColors.inactive,
                          ),
                        ),
                      ),

                      const SizedBox(height: 10),

                      // ========================
                      // EMPTY STATE
                      // ========================
                      if (_history.isEmpty)
                        _buildHistoryEmpty(sheetColors)
                      else
                        // ======================
                        // DAFTAR RIWAYAT
                        // ======================
                        for (final entry in _history) ...[
                          _buildHistoryItem(entry, sheetContext, updateSheet),

                          const SizedBox(height: 10),
                        ],

                      const SizedBox(height: 10),

                      Text(
                        'Riwayat pada halaman ini '
                        'tersimpan selama sesi '
                        'aplikasi berlangsung.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: sheetColors.muted,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
    } catch (error) {
      debugPrint('Gagal membuka riwayat: $error');

      _message('Riwayat tidak dapat dibuka.');
    } finally {
      _historyOpen = false;
    }
  }

  // ==========================================
  // EMPTY STATE RIWAYAT
  //
  // Tidak menggunakan data dummy.
  // ==========================================

  Widget _buildHistoryEmpty(AppThemeColors sheetColors) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: sheetColors.selected,
              borderRadius: BorderRadius.circular(23),
            ),
            child: Icon(
              Icons.history_rounded,
              color: sheetColors.primary,
              size: 35,
            ),
          ),

          const SizedBox(height: 16),

          Text(
            'Belum ada riwayat',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: sheetColors.ink,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),

          const SizedBox(height: 7),

          Text(
            'Hasil terjemahan yang berhasil '
            'akan ditampilkan di sini.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: sheetColors.muted,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // BOTTOM NAVIGATION CADANGAN
  // ==========================================
  // Ini hanya digunakan apabila halaman
  // Translate dibuka tanpa MainTabShell.
  // ==========================================

  Widget _buildBottomNavigation() {
    const icons = [
      Icons.translate_rounded,
      Icons.document_scanner_outlined,
      Icons.school_outlined,
      Icons.menu_book_outlined,
      Icons.settings_outlined,
    ];

    const labels = ['Translate', 'Scan', 'Learn', 'Library', 'Settings'];

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border, width: 1)),
      ),
      child: Row(
        children: List.generate(5, (index) {
          final selected = index == 0;

          return Expanded(
            child: InkWell(
              onTap: () {
                if (selected) return;

                unawaited(_stopAudio());

                openTab(context, index);
              },
              borderRadius: BorderRadius.circular(15),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 35,
                    width: 51,
                    decoration: BoxDecoration(
                      color: selected ? colors.selected : colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      icons[index],
                      color: selected ? colors.primary : colors.inactive,
                      size: 22,
                    ),
                  ),

                  const SizedBox(height: 5),

                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[index],
                      style: TextStyle(
                        color: selected ? colors.primary : colors.muted,
                        fontSize: 11,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ==========================================
// TRANSLATION HISTORY ENTRY
//
// Model riwayat internal halaman Translate.
//
// Bahasa sumber selalu English.
// Bahasa tujuan selalu Indonesia.
//
// Hanya menyimpan hasil terjemahan asli.
// ==========================================

class _TranslationEntry {
  final String original;

  final String translation;

  const _TranslationEntry(this.original, this.translation);
}
