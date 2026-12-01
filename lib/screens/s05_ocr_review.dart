import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:share_plus/share_plus.dart';

import '../nav.dart';
import '../services/learning_store.dart';
import '../services/settings_store.dart';

// ==================================================
// LASTSEEN - HASIL SCAN
//
// 1. Menerima teks OCR dari kamera lama.
// 2. Membacakan teks asli menggunakan TTS.
// 3. Menampilkan terjemahan jika data sudah ada.
// 4. Membacakan hasil terjemahan.
// 5. Menyimpan kata ke Library melalui LearningStore.
// 6. Tidak menggunakan Google ML Kit Translation.
// ==================================================

class S05OcrReview extends StatefulWidget {
  final String? initialText;
  final String? imagePath;
  final bool? englishToIndonesian;

  // Diisi dari sistem penerjemahan temanmu nanti.
  final String? translatedText;

  // Arti kata yang diberikan sistem temanmu.
  final Map<String, String> wordMeanings;

  const S05OcrReview({
    super.key,
    this.initialText,
    this.imagePath,
    this.englishToIndonesian,
    this.translatedText,
    this.wordMeanings = const {},
  });

  @override
  State<S05OcrReview> createState() => _S05OcrReviewState();
}

class _S05OcrReviewState extends State<S05OcrReview>
    with WidgetsBindingObserver {
  static const Color primary = Color(0xFF4664F2);
  static const Color purple = Color(0xFF704CF7);
  static const Color navy = Color(0xFF171B34);
  static const Color muted = Color(0xFF8791AC);
  static const Color background = Color(0xFFF5F7FD);
  static const Color border = Color(0xFFE1E7F4);

  final FlutterTts _tts = FlutterTts();

  List<StudyWord> _savedWords = [];
  int _loadGeneration = 0;
  int _audioGeneration = 0;
  bool _ready = false;
  bool _visible = true;
  bool _foreground = true;

  late final String _originalText;

  bool _saving = false;
  bool get _sentenceSaved =>
      _hasTranslation && _isSaved(_originalText, _translatedText);
  bool _speaking = false;

  late bool _initialEnglishToIndonesian;
  late bool _englishToIndonesian;

  // Terjemahan yang diterima hanya berlaku untuk arah bahasa saat ini.
  // Jika arah ditukar, jangan tampilkan hasil lama sebagai terjemahan baru.
  String get _translatedText =>
      _englishToIndonesian == _initialEnglishToIndonesian
          ? (widget.translatedText?.trim() ?? '')
          : '';

  bool get _hasTranslation => _translatedText.isNotEmpty;

  String get _sourceLanguage => _englishToIndonesian ? 'English' : 'Indonesia';

  String get _targetLanguage => _englishToIndonesian ? 'Indonesia' : 'English';

  @override
  void initState() {
    super.initState();

    _originalText = widget.initialText?.trim() ?? '';
    _initialEnglishToIndonesian = widget.englishToIndonesian ??
        SettingsStore.notifier.value.defaultEnglishToIndonesian;
    _englishToIndonesian = _initialEnglishToIndonesian;
    WidgetsBinding.instance.addObserver(this);
    LearningStore.changes.addListener(_onWordsChanged);
    _initialize();
  }

  Future<void> _initialize() async {
    // Arah yang dikirim kamera lebih diutamakan daripada preferensi.
    try {
      final settings = await SettingsStore.load();
      if (!mounted) return;
      if (widget.englishToIndonesian == null) {
        setState(() {
          _initialEnglishToIndonesian = settings.defaultEnglishToIndonesian;
          _englishToIndonesian = _initialEnglishToIndonesian;
        });
      }
    } catch (_) {
      _showMessage('Pengaturan belum berhasil dimuat.');
    }
    await _loadSavedWords();
    if (!mounted) return;
    setState(() => _ready = true);
    if (SettingsStore.notifier.value.autoPlayAudio && _visible && _foreground) {
      await _playAudio(
        text: _hasTranslation ? _translatedText : _originalText,
        isOriginal: !_hasTranslation,
        automatic: true,
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.of(context);
    if (!_visible) _stopAudio();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _stopAudio();
    } else {
      _loadSavedWords();
    }
  }

  void _onWordsChanged() {
    _loadSavedWords();
  }

  // ==================================================
  // AUDIO
  // ==================================================

  Future<void> _playAudio({
    required String text,
    required bool isOriginal,
    bool automatic = false,
  }) async {
    if (!_ready ||
        !_visible ||
        !_foreground ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent == false) return;
    if (text.trim().isEmpty) {
      if (!automatic) _showMessage('Belum ada teks untuk dibacakan.');
      return;
    }
    final english = isOriginal ? _englishToIndonesian : !_englishToIndonesian;
    final languageCode = english ? 'en-US' : 'id-ID';
    final generation = ++_audioGeneration;
    setState(() => _speaking = true);
    try {
      await _tts.stop();
      if (!mounted || generation != _audioGeneration) return;
      final available = await _tts.isLanguageAvailable(languageCode);
      if (!mounted || generation != _audioGeneration) return;
      if (available != true) {
        if (!automatic) _showMessage('Bahasa pelafalan belum tersedia.');
        return;
      }
      await _tts.setLanguage(languageCode);
      await _tts.setSpeechRate(SettingsStore.notifier.value.ttsSpeechRate);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(true);
      if (!mounted ||
          generation != _audioGeneration ||
          !_visible ||
          !_foreground) return;
      await _tts.speak(text);
    } catch (_) {
      if (mounted && generation == _audioGeneration && !automatic) {
        _showMessage('Gagal memutar audio. Periksa pengaturan suara HP.');
      }
    } finally {
      if (mounted && generation == _audioGeneration) {
        setState(() => _speaking = false);
      }
    }
  }

  Future<void> _stopAudio() async {
    _audioGeneration++;
    if (mounted && _speaking) setState(() => _speaking = false);
    try {
      await _tts.stop();
    } catch (_) {
      // Audio tidak mengganggu navigasi.
    }
  }

  Future<void> _goBack() async {
    if (_saving) return;
    await _stopAudio();
    if (mounted) await Navigator.of(context).maybePop();
  }

  // ==================================================
  // PESAN
  // ==================================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ==================================================
  // DATA KOSAKATA YANG SUDAH TERSIMPAN
  // ==================================================

  Future<void> _loadSavedWords() async {
    final generation = ++_loadGeneration;
    try {
      final snapshot = await LearningStore.load();
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _savedWords = snapshot.words);
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        _showMessage('Kosakata tersimpan belum berhasil dimuat.');
      }
    }
  }

  String _normalize(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  bool _isSaved(String source, String target) {
    if (source.trim().isEmpty || target.trim().isEmpty) return false;
    final english = _englishToIndonesian ? source : target;
    final indonesia = _englishToIndonesian ? target : source;
    return _savedWords.any((item) =>
        _normalize(item.word) == _normalize(english) &&
        _normalize(item.meaning) == _normalize(indonesia));
  }

  Future<bool> _persistPair(String source, String target) async {
    if (source.trim().isEmpty || target.trim().isEmpty) return false;
    final english = _englishToIndonesian ? source : target;
    final indonesia = _englishToIndonesian ? target : source;
    await _loadSavedWords();
    if (!mounted) return false;
    if (_isSaved(source, target)) return false;
    try {
      await LearningStore.addWord(word: english, meaning: indonesia);
    } catch (_) {
      await _loadSavedWords();
      if (_isSaved(source, target)) return false;
      rethrow;
    }
    await _loadSavedWords();
    return true;
  }

  // ==================================================
  // MEMILIH KATA DARI HASIL OCR
  // ==================================================

  List<String> get _scannedWords {
    final words = <String>[];
    final unique = <String>{};

    final matches = RegExp(
      r'[A-Za-zÀ-ÖØ-öø-ÿ]+',
    ).allMatches(_originalText);

    for (final match in matches) {
      final word = match.group(0)!.toLowerCase();

      if (word.length < 3) continue;

      if (!unique.add(word)) continue;

      words.add(word);

      // Maksimal tiga kata seperti desain.
      if (words.length == 3) break;
    }

    return words;
  }

  String _getMeaning(String word) {
    // Arti dari dataset awal tidak boleh dipakai untuk arah sebaliknya.
    if (_englishToIndonesian != _initialEnglishToIndonesian) {
      return '';
    }

    final normalized = word.toLowerCase().trim();

    for (final entry in widget.wordMeanings.entries) {
      if (entry.key.toLowerCase().trim() == normalized) {
        return entry.value.trim();
      }
    }

    return '';
  }

  Future<void> _saveWord(String word) async {
    if (_saving || !_ready) return;
    final meaning = _getMeaning(word);
    if (meaning.isEmpty) {
      _showMessage('Arti kata belum tersedia. Menunggu sistem penerjemahan.');
      return;
    }
    setState(() => _saving = true);
    try {
      final added = await _persistPair(word, meaning);
      _showMessage(added
          ? '"$word" berhasil disimpan ke Library.'
          : 'Kata sudah disimpan.');
    } catch (_) {
      _showMessage('Gagal menyimpan kosakata.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveAllWords() async {
    if (_saving || !_ready) return;
    final availableWords =
        _scannedWords.where((word) => _getMeaning(word).isNotEmpty).toList();
    if (availableWords.isEmpty) {
      _showMessage('Belum ada arti kata yang tersedia.');
      return;
    }
    setState(() => _saving = true);
    int count = 0;
    try {
      for (final word in availableWords) {
        if (!mounted) return;
        if (await _persistPair(word, _getMeaning(word))) count++;
      }
      _showMessage(count == 0
          ? 'Semua kata sudah disimpan.'
          : '$count kata berhasil disimpan.');
    } catch (_) {
      _showMessage(
          '$count kata berhasil disimpan. Ada kata yang gagal disimpan.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveSentence() async {
    if (_saving || !_ready || _sentenceSaved) return;
    if (!_hasTranslation || _originalText.isEmpty) {
      _showMessage(
          'Terjemahan belum tersedia. Menunggu data/model penerjemahan.');
      return;
    }
    setState(() => _saving = true);
    try {
      final added = await _persistPair(_originalText, _translatedText);
      _showMessage(added
          ? 'Hasil scan berhasil disimpan ke Library.'
          : 'Hasil scan sudah disimpan.');
    } catch (_) {
      _showMessage('Gagal menyimpan hasil terjemahan.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ==================================================
  // SALIN HASIL TERJEMAHAN
  // ==================================================

  Future<void> _copyTranslation() async {
    if (!_hasTranslation) {
      _showMessage('Terjemahan belum tersedia.');
      return;
    }

    await Clipboard.setData(
      ClipboardData(text: _translatedText),
    );

    _showMessage('Terjemahan berhasil disalin.');
  }

  // ==================================================
  // BAGIKAN HASIL TERJEMAHAN
  // ==================================================

  Future<void> _shareTranslation() async {
    if (!_hasTranslation) {
      _showMessage('Terjemahan belum tersedia.');
      return;
    }

    try {
      await SharePlus.instance.share(
        ShareParams(
          text: 'Teks asli:\n'
              '$_originalText\n\n'
              'Terjemahan:\n'
              '$_translatedText',
        ),
      );
    } catch (_) {
      _showMessage('Gagal membagikan terjemahan.');
    }
  }

  // ==================================================
  // TOMBOL IKON
  // ==================================================

  Widget _circleButton({
    required IconData icon,
    required VoidCallback? onPressed,
    bool white = false,
  }) {
    return Material(
      shape: const CircleBorder(),
      color: white
          ? Colors.white.withValues(alpha: 0.18)
          : const Color(0xFFF0F3FB),
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(
          icon,
          color: white ? Colors.white : primary,
          size: 22,
        ),
      ),
    );
  }

  // ==================================================
  // HEADER
  // ==================================================

  Widget _buildHeader() {
    return Row(
      children: [
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: _saving ? null : _goBack,
            borderRadius: BorderRadius.circular(18),
            child: const SizedBox(
              width: 49,
              height: 49,
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: navy,
                size: 22,
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hasil Terjemahan',
                style: TextStyle(
                  color: navy,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Dari hasil scan kamera',
                style: TextStyle(
                  color: muted,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==================================================
  // LABEL PADA FOTO
  // ==================================================

  Widget _photoLabel({
    required String title,
    required Color color,
    required Color textColor,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(25),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: textColor, size: 14),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              color: textColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ==================================================
  // PREVIEW FOTO ASLI ATAU TEKS OCR
  // ==================================================

  Widget _buildPhotoPreview() {
    final path = widget.imagePath;

    final hasPhoto =
        !kIsWeb && path != null && path.isNotEmpty && File(path).existsSync();

    return Container(
      width: double.infinity,
      height: 185,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF252C50),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Stack(
        children: [
          if (hasPhoto)
            Positioned.fill(
              child: Image.file(
                File(path),
                fit: BoxFit.cover,
              ),
            )
          else
            Center(
              child: Container(
                width: 230,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F3FB),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  _originalText.isEmpty
                      ? 'Belum ada hasil scan.'
                      : _originalText,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF29335D),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          Positioned(
            top: 14,
            left: 14,
            child: _photoLabel(
              title: hasPhoto ? 'Foto asli' : 'Teks OCR',
              color: const Color(0xFF202745),
              textColor: Colors.white,
              icon: Icons.circle,
            ),
          ),
          if (_originalText.isNotEmpty)
            Positioned(
              top: 14,
              right: 14,
              child: _photoLabel(
                title: 'Terbaca',
                color: const Color(0xFFDEF8E9),
                textColor: const Color(0xFF148F62),
                icon: Icons.check_rounded,
              ),
            ),
        ],
      ),
    );
  }

  // ==================================================
  // PILIHAN BAHASA
  // ==================================================

  void _toggleLanguageDirection() {
    if (_saving || !_ready) return;
    _stopAudio();
    setState(() => _englishToIndonesian = !_englishToIndonesian);

    _showMessage('Arah bahasa: $_sourceLanguage → $_targetLanguage');
  }

  Widget _buildLanguageBar() {
    return Container(
      height: 59,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Center(
              child: Text(
                _sourceLanguage,
                style: const TextStyle(
                  color: navy,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Arah bahasa',
            onPressed: _saving || !_ready ? null : _toggleLanguageDirection,
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFFE9EEFF),
            ),
            icon: const Icon(
              Icons.sync_alt_rounded,
              color: primary,
              size: 25,
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                _targetLanguage,
                style: const TextStyle(
                  color: navy,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================================================
  // KARTU TEKS ASLI + AUDIO
  // ==================================================

  Widget _buildOriginalCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(27),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _sourceLanguage.toUpperCase(),
                  style: const TextStyle(
                    color: muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 13),
                Text(
                  _originalText.isEmpty
                      ? 'Tidak ada teks yang terbaca.'
                      : _originalText,
                  style: const TextStyle(
                    color: navy,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _circleButton(
            icon: _speaking ? Icons.stop_rounded : Icons.volume_up_rounded,
            onPressed: _originalText.isEmpty
                ? null
                : () {
                    if (_speaking) {
                      _stopAudio();
                    } else {
                      _playAudio(
                        text: _originalText,
                        isOriginal: true,
                      );
                    }
                  },
          ),
        ],
      ),
    );
  }

  // ==================================================
  // KARTU HASIL TERJEMAHAN + AUDIO
  // ==================================================

  Widget _buildTranslationCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [primary, purple],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(29),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: 0.20),
            blurRadius: 22,
            offset: const Offset(0, 11),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '✦  ${_targetLanguage.toUpperCase()}',
            style: const TextStyle(
              color: Color(0xFFE2E6FF),
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          if (_hasTranslation)
            Text(
              _translatedText,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.w800,
                height: 1.4,
              ),
            )
          else
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.hourglass_top_rounded,
                  color: Colors.white,
                  size: 29,
                ),
                SizedBox(height: 12),
                Text(
                  'Terjemahan belum tersedia',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 9),
                Text(
                  'Teks sudah berhasil dibaca. '
                  'Hasil terjemahan akan muncul '
                  'setelah data atau model '
                  'penerjemahan terhubung.',
                  style: TextStyle(
                    color: Color(0xFFE4E8FF),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 22),
          Row(
            children: [
              _circleButton(
                icon: _speaking ? Icons.stop_rounded : Icons.volume_up_rounded,
                white: true,
                onPressed: () {
                  if (_speaking) {
                    _stopAudio();
                    return;
                  }
                  if (!_hasTranslation) {
                    _showMessage(
                      'Belum ada hasil terjemahan '
                      'untuk dibacakan.',
                    );
                    return;
                  }

                  _playAudio(
                    text: _translatedText,
                    isOriginal: false,
                  );
                },
              ),
              const SizedBox(width: 10),
              _circleButton(
                icon: Icons.copy_rounded,
                white: true,
                onPressed: _copyTranslation,
              ),
              const SizedBox(width: 10),
              _circleButton(
                icon: Icons.ios_share_rounded,
                white: true,
                onPressed: _shareTranslation,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==================================================
  // KARTU KOSAKATA
  // ==================================================

  Widget _buildWordCard(String word) {
    final meaning = _getMeaning(word);
    final saved = _isSaved(word, meaning);

    return Container(
      width: 143,
      margin: const EdgeInsets.only(right: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.topRight,
            child: InkWell(
              onTap: _saving || !_ready ? null : () => _saveWord(word),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(
                  color: Color(0xFFE9EEFF),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  saved ? Icons.check_rounded : Icons.add_rounded,
                  color: primary,
                  size: 21,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            word,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: navy,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            meaning.isEmpty ? 'Arti belum tersedia' : meaning,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: muted,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  // ==================================================
  // KATA YANG BISA DIPELAJARI
  // ==================================================

  Widget _buildLearnableWords() {
    final words = _scannedWords;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Kata yang bisa dipelajari',
                style: TextStyle(
                  color: navy,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            TextButton(
              onPressed:
                  _saving || !_ready || words.isEmpty ? null : _saveAllWords,
              child: const Text(
                'Simpan semua',
                style: TextStyle(
                  color: primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (words.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Belum ada kosakata hasil scan.',
              style: TextStyle(color: muted),
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: words.map(_buildWordCard).toList(),
            ),
          ),
      ],
    );
  }

  // ==================================================
  // TOMBOL SCAN LAGI DAN SIMPAN
  // ==================================================

  Widget _buildBottomActions() {
    return Row(
      children: [
        Expanded(
          flex: 4,
          child: OutlinedButton.icon(
            onPressed: _saving ? null : _goBack,
            icon: const Icon(
              Icons.camera_alt_outlined,
              size: 19,
            ),
            label: const FittedBox(
              child: Text('Scan lagi'),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 59),
              backgroundColor: Colors.white,
              foregroundColor: navy,
              side: const BorderSide(color: border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(25),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 7,
          child: ElevatedButton.icon(
            onPressed: _saving || !_ready ? null : _saveSentence,
            icon: Icon(
              _sentenceSaved
                  ? Icons.check_rounded
                  : Icons.bookmark_border_rounded,
              size: 21,
            ),
            label: FittedBox(
              child: Text(
                _sentenceSaved ? 'Tersimpan' : 'Simpan ke Kosakata',
              ),
            ),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 59),
              foregroundColor: Colors.white,
              backgroundColor: primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(25),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ==================================================
  // NAVIGASI BAWAH
  // ==================================================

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
      padding: const EdgeInsets.fromLTRB(8, 9, 8, 8),
      color: Colors.white,
      child: Row(
        children: List.generate(5, (index) {
          final active = index == 1;

          return Expanded(
            child: InkWell(
              onTap: _saving
                  ? null
                  : () async {
                      await _stopAudio();
                      if (mounted) openTab(context, index);
                    },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 34,
                    decoration: BoxDecoration(
                      color:
                          active ? const Color(0xFFE8EDFF) : Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      icons[index],
                      color: active ? primary : muted,
                      size: 22,
                    ),
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    child: Text(
                      labels[index],
                      style: TextStyle(
                        color: active ? primary : muted,
                        fontSize: 10,
                        fontWeight: active ? FontWeight.w800 : FontWeight.w500,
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

  // ==================================================
  // TAMPILAN UTAMA
  // ==================================================

  @override
  Widget build(BuildContext context) {
    final embedded = MainTabShell.isEmbedded(context);

    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    20,
                    18,
                    20,
                    25,
                  ),
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 22),
                    _buildPhotoPreview(),
                    const SizedBox(height: 17),
                    _buildLanguageBar(),
                    const SizedBox(height: 17),
                    _buildOriginalCard(),
                    const SizedBox(height: 17),
                    _buildTranslationCard(),
                    const SizedBox(height: 23),
                    _buildLearnableWords(),
                    const SizedBox(height: 23),
                    _buildBottomActions(),
                  ],
                ),
              ),
              if (!embedded) _buildBottomNavigation(),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LearningStore.changes.removeListener(_onWordsChanged);
    _audioGeneration++;
    _loadGeneration++;
    _tts.stop();
    super.dispose();
  }
}
