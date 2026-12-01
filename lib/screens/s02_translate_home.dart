import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter/services.dart';

import '../nav.dart';
import '../services/settings_store.dart';
import '../services/learning_store.dart';
import '../widgets/app_widgets.dart';
import 's06_import_document.dart';
import 's09_quiz_setup.dart';

typedef TranslateText = Future<String> Function(
  String text,
  String sourceCode,
  String targetCode,
);

class S02TranslateHome extends StatefulWidget {
  // Hubungkan fungsi model asli melalui parameter ini.
  final TranslateText? translator;
  const S02TranslateHome({
    super.key,
    this.initialText,
    this.translator,
  });

  final String? initialText;

  @override
  State<S02TranslateHome> createState() => _S02TranslateHomeState();
}

class _S02TranslateHomeState extends State<S02TranslateHome>
    with WidgetsBindingObserver {
  // WARNA APLIKASI
  static const Color primary = Color(0xFF4361EE);
  ThemeData get _theme => Theme.of(context);
  bool get _isDark => _theme.brightness == Brightness.dark;
  Color get navy =>
      _isDark ? _theme.colorScheme.onSurface : const Color(0xFF15192D);
  Color get muted =>
      _isDark ? _theme.colorScheme.onSurfaceVariant : const Color(0xFF8089A1);
  Color get background =>
      _isDark ? _theme.scaffoldBackgroundColor : const Color(0xFFF8F9FD);
  Color get border =>
      _isDark ? _theme.colorScheme.outline : const Color(0xFFDDE3F0);
  Color get lightBlue =>
      _isDark ? _theme.colorScheme.primaryContainer : const Color(0xFFE9EEFF);
  Color get _surface => _isDark ? _theme.colorScheme.surface : Colors.white;
  Color get _accent => _isDark ? _theme.colorScheme.primary : primary;

  late final TextEditingController _textController;

  String _sourceLanguage = 'English';
  String _targetLanguage = 'Indonesia';

  final List<String> _languages = [
    'English',
    'Indonesia',
  ];

  bool _translating = false;
  bool _translated = false;
  bool _audioLoading = false;
  bool _audioPlaying = false;
  bool _saved = false;

  String? _error;

  final FlutterTts _tts = FlutterTts();
  String _result = '';
  bool _saving = false;
  bool _visible = true;
  bool _foreground = true;
  int _request = 0;
  int _speech = 0;
  int _savedCheck = 0;
  final List<_TranslationEntry> _history = [];
  bool _defaultDirection = true;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.initialText);
    _defaultDirection = SettingsStore.notifier.value.defaultEnglishToIndonesian;
    _applyDirection(_defaultDirection);
    SettingsStore.notifier.addListener(_settingsChanged);
    LearningStore.changes.addListener(_refreshSaved);
    WidgetsBinding.instance.addObserver(this);
  }

  void _applyDirection(bool english) {
    _sourceLanguage = english ? 'English' : 'Indonesia';
    _targetLanguage = english ? 'Indonesia' : 'English';
  }

  void _settingsChanged() {
    final direction = SettingsStore.notifier.value.defaultEnglishToIndonesian;
    if (!mounted || direction == _defaultDirection) return;
    _defaultDirection = direction;
    _invalidate();
    setState(() => _applyDirection(direction));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.of(context);
    if (!_visible) unawaited(_stopAudio());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) unawaited(_stopAudio());
  }

  @override
  void dispose() {
    SettingsStore.notifier.removeListener(_settingsChanged);
    LearningStore.changes.removeListener(_refreshSaved);
    WidgetsBinding.instance.removeObserver(this);
    _request++;
    _speech++;
    _savedCheck++;
    unawaited(_tts.stop().then<void>((_) {}, onError: (Object _) {}));
    _textController.dispose();
    super.dispose();
  }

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

  Future<void> _translate() async {
    if (_translating || _saving) return;
    final input = _textController.text.trim();
    _invalidate();
    if (input.isEmpty) {
      setState(() => _error = 'Tulis atau tempel teks terlebih dahulu.');
      return;
    }
    final translator = widget.translator;
    if (translator == null) {
      setState(() => _error = 'Model penerjemahan belum terhubung.');
      return;
    }
    final request = ++_request;
    final english = _sourceLanguage == 'English';
    setState(() => _translating = true);
    try {
      if (SettingsStore.notifier.value.hapticFeedback) {
        await HapticFeedback.selectionClick();
      }
      final result = (await translator(
              input, english ? 'en' : 'id', english ? 'id' : 'en'))
          .trim();
      if (!mounted || request != _request) return;
      if (result.isEmpty) throw StateError('Hasil kosong');
      setState(() {
        _result = result;
        _translated = true;
        _history.removeWhere((e) =>
            e.original == input &&
            e.english == english &&
            e.translation == result);
        _history.insert(0, _TranslationEntry(input, result, english));
        if (_history.length > 50) _history.removeLast();
      });
      await _refreshSaved();
      if (mounted &&
          request == _request &&
          _visible &&
          _foreground &&
          SettingsStore.notifier.value.autoPlayAudio) {
        unawaited(_toggleAudio());
      }
    } catch (_) {
      if (mounted && request == _request) {
        setState(() => _error = 'Terjemahan gagal. Silakan coba lagi.');
      }
    } finally {
      if (mounted && request == _request) {
        setState(() => _translating = false);
      }
    }
  }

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
    } catch (_) {}
  }

  Future<void> _toggleAudio() async {
    if (_audioPlaying || _audioLoading) {
      await _stopAudio();
      return;
    }
    if (!_translated || !_visible || !_foreground) return;
    final text = _result;
    final language = _targetLanguage == 'English' ? 'en-US' : 'id-ID';
    final speech = ++_speech;
    setState(() => _audioLoading = true);
    try {
      await _tts.stop();
      if (await _tts.isLanguageAvailable(language) != true) {
        throw StateError('Bahasa suara belum tersedia');
      }
      await _tts.setLanguage(language);
      await _tts.setSpeechRate(SettingsStore.notifier.value.ttsSpeechRate);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(true);
      if (!mounted || speech != _speech || !_visible || !_foreground) return;
      setState(() {
        _audioLoading = false;
        _audioPlaying = true;
      });
      await _tts.speak(text);
    } catch (_) {
      if (mounted && speech == _speech)
        _message('Pelafalan tidak dapat diputar.');
    } finally {
      if (mounted && speech == _speech) {
        setState(() {
          _audioLoading = false;
          _audioPlaying = false;
        });
      }
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _normalize(String text) =>
      text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _refreshSaved() async {
    if (!mounted || !_translated) return;
    final generation = ++_savedCheck;
    final english = _sourceLanguage == 'English';
    final word = english ? _textController.text : _result;
    final meaning = english ? _result : _textController.text;
    try {
      final snapshot = await LearningStore.load();
      if (!mounted || generation != _savedCheck) return;
      setState(() => _saved = snapshot.words.any((w) =>
          _normalize(w.word) == _normalize(word) &&
          _normalize(w.meaning) == _normalize(meaning)));
    } catch (_) {/* Simpan tetap melakukan pemeriksaan di LearningStore. */}
  }

  Future<void> _saveResult() async {
    if (_saving || !_translated || _saved) return;
    final english = _sourceLanguage == 'English';
    final word = english ? _textController.text.trim() : _result;
    final meaning = english ? _result : _textController.text.trim();
    setState(() => _saving = true);
    try {
      await LearningStore.addWord(word: word, meaning: meaning);
      await _refreshSaved();
      _message('Terjemahan disimpan ke Library.');
    } catch (_) {
      await _refreshSaved();
      _message(_saved
          ? 'Terjemahan sudah tersimpan.'
          : 'Gagal menyimpan terjemahan.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // TEMPEL TEKS
  Future<void> _pasteText() async {
    final data = await Clipboard.getData(
      Clipboard.kTextPlain,
    );

    if (!mounted) return;

    final pastedText = data?.text;

    if (pastedText == null || pastedText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tidak ada teks di clipboard.'),
        ),
      );
      return;
    }

    _textController.text = pastedText;
    _invalidate();
  }

  // ==========================================
  // HALAMAN UTAMA
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 26,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 26),

                      _buildHeader(),

                      const SizedBox(height: 32),

                      Text(
                        'Mau terjemahin apa hari ini?',
                        style: TextStyle(
                          color: navy,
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
            color: navy,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  // ==========================================
  // PILIHAN BAHASA TANPA IKON TUKAR
  // ==========================================
  Widget _buildLanguageSelector() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _languageCard(
            label: 'Dari',
            language: _sourceLanguage,
            onSelected: (value) {
              _invalidate();
              setState(() {
                _sourceLanguage = value;

                if (_sourceLanguage == _targetLanguage) {
                  _targetLanguage =
                      value == 'English' ? 'Indonesia' : 'English';
                }
              });
            },
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _languageCard(
            label: 'Ke',
            language: _targetLanguage,
            onSelected: (value) {
              _invalidate();
              setState(() {
                _targetLanguage = value;

                if (_targetLanguage == _sourceLanguage) {
                  _sourceLanguage =
                      value == 'English' ? 'Indonesia' : 'English';
                }
              });
            },
          ),
        ),
      ],
    );
  }

  // ==========================================
  // KARTU BAHASA RESPONSIF
  // ==========================================
  Widget _languageCard({
    required String label,
    required String language,
    required ValueChanged<String> onSelected,
  }) {
    return PopupMenuButton<String>(
      tooltip: 'Pilih bahasa $label',
      color: _surface,
      initialValue: language,
      onSelected: onSelected,
      itemBuilder: (context) {
        return _languages.map((item) {
          return PopupMenuItem<String>(
            value: item,
            child: Text(item),
          );
        }).toList();
      },
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(
          minHeight: 76,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        decoration: BoxDecoration(
          color: _surface,
          border: Border.all(
            color: _isDark ? border : const Color(0xFFD9DEEB),
            width: 1.4,
          ),
          borderRadius: BorderRadius.circular(17),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: muted,
              ),
            ),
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
                      color: navy,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: muted,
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
        color: _surface,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(
          color: border,
          width: 1.3,
        ),
      ),
      child: Column(
        children: [
          TextField(
            controller: _textController,
            minLines: 3,
            maxLines: 4,
            style: TextStyle(
              color: navy,
              fontSize: 16,
              height: 1.5,
            ),
            decoration: InputDecoration(
              filled: false,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              isDense: true,
              hintText: 'Tulis atau tempel teks yang ingin diterjemahkan...',
              hintStyle: TextStyle(
                color: _isDark ? muted : const Color(0xFF99A2B8),
                fontSize: 16,
                height: 1.5,
              ),
            ),
            onChanged: (_) => _invalidate(),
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
                    onPressed: _translating ? null : _translate,
                    icon: _translating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(
                            Icons.auto_awesome_rounded,
                            size: 17,
                          ),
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
                      backgroundColor: primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: _isDark
                          ? const Color(0xFF394568)
                          : const Color(0xFF9DACF4),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                      ),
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
        color: _isDark ? lightBlue : const Color(0xFFF0F2FC),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 43,
            height: 43,
            child: Icon(
              icon,
              color: _accent,
              size: 19,
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // HASIL TERJEMAHAN
  // ==========================================
  Widget _buildTranslationResult() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: lightBlue,
        borderRadius: BorderRadius.circular(21),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hasil terjemahan',
            style: TextStyle(
              color: muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _result,
            style: TextStyle(
              color: _accent,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: _toggleAudio,
                icon: Icon(
                  _audioLoading
                      ? Icons.hourglass_empty
                      : _audioPlaying
                          ? Icons.stop_rounded
                          : Icons.volume_up_rounded,
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                onPressed: _saving || _saved ? null : _saveResult,
                icon: Icon(
                  _saved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: _accent,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  unawaited(_stopAudio());
                  pushScreen(
                    context,
                    const S09QuizSetup(),
                  );
                },
                icon: const Icon(
                  Icons.quiz_outlined,
                  size: 19,
                ),
                label: const Text('Coba Quiz'),
                style: TextButton.styleFrom(
                  foregroundColor: _accent,
                ),
              ),
            ],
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
              pushScreen(
                context,
                const S06ImportDocument(),
              );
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
      color: dark ? (_isDark ? _surface : const Color(0xFF15192D)) : lightBlue,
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
                  color: dark ? primary : _surface,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  icon,
                  color: dark ? Colors.white : _accent,
                  size: 24,
                ),
              ),
              const Spacer(),
              Text(
                title,
                style: TextStyle(
                  color: dark ? Colors.white : navy,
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
                  color: dark
                      ? const Color(0xFFADB6CE)
                      : (_isDark ? muted : const Color(0xFF66749B)),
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
                color: navy,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: _showHistory,
              child: Text(
                'Lihat semua',
                style: TextStyle(
                  color: _accent,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(23),
            border: Border.all(
              color: border,
              width: 1.3,
            ),
          ),
          child: Column(
            children: [
              if (_history.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 17),
                  child: Text('Belum ada riwayat terjemahan.',
                      style: TextStyle(color: muted)),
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
  // ITEM RIWAYAT
  // ==========================================
  Widget _recentItem(_TranslationEntry entry, {VoidCallback? close}) {
    final original = entry.original;
    final translation = entry.translation;
    return InkWell(
      onTap: () {
        _invalidate();
        _textController.text = original;
        setState(() {
          _applyDirection(entry.english);
          _result = translation;
          _translated = true;
        });
        unawaited(_refreshSaved());
        close?.call();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: 17,
        ),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                original,
                style: TextStyle(
                  color: navy,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                translation,
                style: TextStyle(
                  color: muted,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // RIWAYAT SESI
  void _showHistory() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: _surface,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(24),
          children: [
            Text('Riwayat terjemahan',
                style: TextStyle(
                    color: navy, fontSize: 21, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            if (_history.isEmpty) const Text('Belum ada riwayat terjemahan.'),
            for (final entry in _history)
              _recentItem(entry, close: () => Navigator.pop(sheetContext)),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // BOTTOM NAVIGATION CADANGAN
  // ==========================================
  // Ini hanya digunakan apabila halaman Translate
  // dibuka tanpa MainTabShell.
  Widget _buildBottomNavigation() {
    const icons = [
      Icons.translate_rounded,
      Icons.document_scanner_outlined,
      Icons.school_outlined,
      Icons.menu_book_outlined,
      Icons.settings_outlined,
    ];

    const labels = [
      'Translate',
      'Scan',
      'Learn',
      'Library',
      'Settings',
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(
        12,
        9,
        12,
        8,
      ),
      decoration: BoxDecoration(
        color: _surface,
        border: Border(
          top: BorderSide(
            color: border,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: List.generate(5, (index) {
          final selected = index == 0;

          return Expanded(
            child: InkWell(
              onTap: () {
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
                      color: selected ? lightBlue : Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      icons[index],
                      color: selected
                          ? _accent
                          : (_isDark
                              ? const Color(0xFF7D87A6)
                              : const Color(0xFF9BA5BF)),
                      size: 22,
                    ),
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[index],
                      style: TextStyle(
                        color: selected ? _accent : muted,
                        fontSize: 11,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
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

class _TranslationEntry {
  final String original;
  final String translation;
  final bool english;
  const _TranslationEntry(this.original, this.translation, this.english);
}
