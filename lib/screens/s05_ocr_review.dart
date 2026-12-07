import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:share_plus/share_plus.dart';

import '../nav.dart';
import '../services/learning_store.dart';
import '../services/settings_store.dart';
import '../theme/theme_extensions.dart';

// ==================================================
// LASTSEEN - HASIL SCAN
//
// 1. Menerima teks OCR dari kamera dan galeri.
// 2. Membacakan teks asli menggunakan TTS.
// 3. Menampilkan terjemahan jika data sudah ada.
// 4. Membacakan hasil terjemahan.
// 5. Menyimpan kata ke Library melalui LearningStore.
// 6. Tidak menggunakan Google ML Kit Translation.
// 7. Mendukung koreksi teks hasil OCR.
// 8. Menyalin teks asli dan terjemahan.
// 9. Preview foto dengan zoom dan pan.
// 10. Arah bahasa English -> Indonesia.
// 11. Autoplay hanya hasil terjemahan.
// 12. Pengelolaan lifecycle audio.
//
// Tidak menggunakan hasil terjemahan dummy.
// Desain utama tetap dipertahankan.
// ==================================================

// ==================================================
// TRANSLATION CALLBACK
//
// Digunakan ketika model penerjemah asli
// sudah siap diintegrasikan.
// ==================================================

typedef OcrTranslateText = Future<String> Function(
  String text,
  String sourceCode,
  String targetCode,
);

class S05OcrReview extends StatefulWidget {
  final String? initialText;

  final String? imagePath;

  // Dipertahankan agar pemanggilan dari
  // Smart Scan lama tetap kompatibel.
  final bool? englishToIndonesian;

  // Diisi dari sistem penerjemahan asli.
  final String? translatedText;

  // Arti kata yang diberikan sistem penerjemahan.
  final Map<String, String> wordMeanings;

  // Callback penerjemah untuk integrasi berikutnya.
  final OcrTranslateText? translator;

  // Informasi sumber OCR bersifat opsional.
  //
  // Contoh:
  // Kamera
  // Galeri
  final String? sourceLabel;

  const S05OcrReview({
    super.key,
    this.initialText,
    this.imagePath,
    this.englishToIndonesian,
    this.translatedText,
    this.wordMeanings = const {},
    this.translator,
    this.sourceLabel,
  });

  @override
  State<S05OcrReview> createState() => _S05OcrReviewState();
}

class _S05OcrReviewState extends State<S05OcrReview>
    with WidgetsBindingObserver {
  // ==================================================
  // THEME
  // ==================================================

  AppThemeColors get colors => context.appColors;

  // ==================================================
  // CONTROLLER
  // ==================================================

  final FlutterTts _tts = FlutterTts();

  // ==================================================
  // STATE
  // ==================================================

  List<StudyWord> _savedWords = [];

  Map<String, String> _wordMeanings = {};

  int _loadGeneration = 0;

  int _audioGeneration = 0;

  int _translationGeneration = 0;

  bool _ready = false;

  bool _visible = true;

  bool _foreground = true;

  bool _saving = false;

  bool _speaking = false;

  bool _speakingOriginal = false;

  bool _translating = false;

  bool _editing = false;

  bool _photoOpen = false;

  bool _textEdited = false;

  late String _originalText;

  String _translatedText = '';

  String? _translationError;

  // ==================================================
  // ARAH BAHASA
  //
  // Mengikuti cakupan SRS:
  // English -> Indonesia.
  // ==================================================

  static const String _sourceLanguage = 'English';

  static const String _targetLanguage = 'Indonesia';

  static const String _sourceCode = 'en';

  static const String _targetCode = 'id';

  bool get _hasTranslation => _translatedText.trim().isNotEmpty;

  bool get _hasOriginalText => _originalText.trim().isNotEmpty;

  bool get _sentenceSaved =>
      _hasTranslation && _isSaved(_originalText, _translatedText);

  bool get _hasLearnableWords =>
      _scannedWords.any((word) => _getMeaning(word).isNotEmpty);

  bool get _hasUnsavedWords => _scannedWords.any((word) {
    final meaning = _getMeaning(word);

    return meaning.isNotEmpty && !_isSaved(word, meaning);
  });

  bool get _canPlayAudio {
    if (!mounted ||
        !_ready ||
        !_visible ||
        !_foreground ||
        _editing ||
        _photoOpen) {
      return false;
    }

    return ModalRoute.of(context)?.isCurrent ?? true;
  }

  // ==================================================
  // LIFECYCLE
  // ==================================================

  @override
  void initState() {
    super.initState();

    _originalText = widget.initialText?.trim() ?? '';

    // Terjemahan dari pemanggilan lama hanya
    // digunakan apabila arah bahasa sesuai.
    //
    // Mencegah hasil Indonesia -> English
    // ditampilkan sebagai English -> Indonesia.

    final compatibleDirection =
        widget.englishToIndonesian ??
        SettingsStore.notifier.value.defaultEnglishToIndonesian;

    if (compatibleDirection) {
      _translatedText = widget.translatedText?.trim() ?? '';

      _wordMeanings = Map<String, String>.from(widget.wordMeanings);
    }

    WidgetsBinding.instance.addObserver(this);

    LearningStore.changes.addListener(_onWordsChanged);

    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await SettingsStore.load();
    } catch (error) {
      debugPrint('Gagal memuat pengaturan OCR: $error');

      _showMessage('Pengaturan belum berhasil dimuat.');
    }

    if (!mounted) return;

    await _loadSavedWords();

    if (!mounted) return;

    setState(() {
      _ready = true;
    });

    // ==============================================
    // AUTOPLAY
    //
    // Hanya membacakan hasil terjemahan.
    // Tidak membacakan teks asli secara otomatis
    // ketika hasil terjemahan belum tersedia.
    // ==============================================

    if (_hasTranslation &&
        SettingsStore.notifier.value.autoPlayAudio &&
        _canPlayAudio) {
      await _playAudio(
        text: _translatedText,
        isOriginal: false,
        automatic: true,
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _visible = TickerMode.valuesOf(context).enabled;

    if (!_visible) {
      unawaited(_stopAudio());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;

    if (!_foreground) {
      unawaited(_stopAudio());
    } else {
      unawaited(_loadSavedWords());
    }
  }

  void _onWordsChanged() {
    unawaited(_loadSavedWords());
  }

  // ==================================================
  // AUDIO SESSION
  // ==================================================

  bool _isAudioActive(int generation) {
    return mounted && generation == _audioGeneration && _canPlayAudio;
  }

  // ==================================================
  // AUDIO
  //
  // Teks asli menggunakan English.
  // Terjemahan menggunakan Indonesia.
  //
  // Setiap proses asynchronous diperiksa
  // agar sesi lama tidak mengganggu sesi baru.
  // ==================================================

  Future<void> _playAudio({
    required String text,
    required bool isOriginal,
    bool automatic = false,
  }) async {
    if (!_canPlayAudio) return;

    final value = text.trim();

    if (value.isEmpty) {
      if (!automatic) {
        _showMessage('Belum ada teks untuk dibacakan.');
      }

      return;
    }

    // Mencegah autoplay mengulang audio
    // yang sedang diputar.

    if (automatic && _speaking) {
      return;
    }

    final languageCode = isOriginal ? 'en-US' : 'id-ID';

    final generation = ++_audioGeneration;

    setState(() {
      _speaking = true;

      _speakingOriginal = isOriginal;
    });

    try {
      await _tts.stop();

      if (!_isAudioActive(generation)) {
        return;
      }

      final available = await _tts.isLanguageAvailable(languageCode);

      if (!_isAudioActive(generation)) {
        return;
      }

      if (available != true) {
        _showMessage(
          isOriginal
              ? 'Pelafalan Bahasa Inggris belum tersedia.'
              : 'Pelafalan Bahasa Indonesia belum tersedia.',
        );

        return;
      }

      await _tts.setLanguage(languageCode);

      if (!_isAudioActive(generation)) {
        return;
      }

      await _tts.setSpeechRate(SettingsStore.notifier.value.ttsSpeechRate);

      if (!_isAudioActive(generation)) {
        return;
      }

      await _tts.setVolume(1.0);

      if (!_isAudioActive(generation)) {
        return;
      }

      await _tts.setPitch(1.0);

      if (!_isAudioActive(generation)) {
        return;
      }

      await _tts.awaitSpeakCompletion(true);

      if (!_isAudioActive(generation)) {
        return;
      }

      await _tts.speak(value);
    } catch (error) {
      debugPrint('Gagal memutar audio OCR: $error');

      if (_isAudioActive(generation)) {
        _showMessage(
          'Gagal memutar audio. '
          'Periksa pengaturan suara HP.',
        );
      }
    } finally {
      if (mounted && generation == _audioGeneration) {
        setState(() {
          _speaking = false;

          _speakingOriginal = false;
        });
      }
    }
  }

  // ==================================================
  // TOGGLE ORIGINAL AUDIO
  // ==================================================

  Future<void> _toggleOriginalAudio() async {
    if (!_hasOriginalText || !_ready) {
      return;
    }

    if (_speaking && _speakingOriginal) {
      await _stopAudio();

      return;
    }

    await _playAudio(text: _originalText, isOriginal: true);
  }

  // ==================================================
  // TOGGLE TRANSLATION AUDIO
  // ==================================================

  Future<void> _toggleTranslationAudio() async {
    if (!_hasTranslation || !_ready) {
      return;
    }

    if (_speaking && !_speakingOriginal) {
      await _stopAudio();

      return;
    }

    await _playAudio(text: _translatedText, isOriginal: false);
  }

  // ==================================================
  // STOP AUDIO
  // ==================================================

  Future<void> _stopAudio() async {
    _audioGeneration++;

    if (mounted && _speaking) {
      setState(() {
        _speaking = false;

        _speakingOriginal = false;
      });
    }

    try {
      await _tts.stop();
    } catch (error) {
      debugPrint('Gagal menghentikan audio OCR: $error');

      // Audio tidak mengganggu navigasi.
    }
  }

  // ==================================================
  // BACK
  // ==================================================

  Future<void> _goBack() async {
    if (_saving || _editing || _photoOpen) {
      return;
    }

    await _stopAudio();

    if (!mounted) return;

    await Navigator.of(context).maybePop();
  }

  // ==================================================
  // PESAN
  // ==================================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ==================================================
  // DATA KOSAKATA YANG SUDAH TERSIMPAN
  // ==================================================

  Future<void> _loadSavedWords() async {
    final generation = ++_loadGeneration;

    try {
      final snapshot = await LearningStore.load();

      if (!mounted || generation != _loadGeneration) {
        return;
      }

      setState(() {
        _savedWords = snapshot.words;
      });
    } catch (error) {
      debugPrint('Gagal memuat kosakata OCR: $error');

      if (mounted && generation == _loadGeneration) {
        _showMessage('Kosakata tersimpan belum berhasil dimuat.');
      }
    }
  }

  String _normalize(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  bool _isSaved(String source, String target) {
    if (source.trim().isEmpty || target.trim().isEmpty) {
      return false;
    }

    return _savedWords.any(
      (item) =>
          _normalize(item.word) == _normalize(source) &&
          _normalize(item.meaning) == _normalize(target),
    );
  }

  Future<bool> _persistPair(String source, String target) async {
    final english = source.trim();

    final indonesia = target.trim();

    if (english.isEmpty || indonesia.isEmpty) {
      return false;
    }

    await _loadSavedWords();

    if (!mounted) return false;

    if (_isSaved(english, indonesia)) {
      return false;
    }

    try {
      await LearningStore.addWord(word: english, meaning: indonesia);
    } catch (_) {
      await _loadSavedWords();

      if (_isSaved(english, indonesia)) {
        return false;
      }

      rethrow;
    }

    await _loadSavedWords();

    return true;
  }

  // ==================================================
  // EDIT TEKS HASIL OCR
  //
  // Pengguna dapat memperbaiki teks yang
  // salah terbaca oleh OCR.
  //
  // Jika teks berubah:
  // - Hasil terjemahan lama dibatalkan.
  // - Arti kata lama dibersihkan.
  // - Kosakata dihitung ulang.
  //
  // Tidak mengubah gambar asli.
  // Tidak menghapus kosakata Library.
  // ==================================================

  Future<void> _editOriginalText() async {
    if (_saving || _editing || !_ready || _photoOpen) {
      return;
    }

    setState(() {
      _editing = true;
    });

    try {
      await _stopAudio();

      if (!mounted) return;

      final editedText = await showDialog<String>(
        context: context,
        builder: (_) => _OcrEditDialog(initialText: _originalText),
      );

      if (!mounted || editedText == null) {
        return;
      }

      final text = editedText.trim();

      if (text.isEmpty || text == _originalText) {
        return;
      }

      // Membatalkan proses terjemahan lama.

      _translationGeneration++;

      setState(() {
        _originalText = text;

        _translatedText = '';

        _wordMeanings = {};

        _translationError = null;

        _translating = false;

        _textEdited = true;
      });

      _showMessage('Teks hasil OCR berhasil diperbarui.');
    } catch (error) {
      debugPrint('Gagal mengedit teks OCR: $error');

      _showMessage('Teks hasil OCR gagal diperbarui.');
    } finally {
      if (mounted) {
        setState(() {
          _editing = false;
        });
      }
    }
  }

  // ==================================================
  // TRANSLATE ORIGINAL TEXT
  //
  // Menggunakan model asli melalui callback.
  //
  // Tidak menggunakan dataset atau
  // terjemahan dummy.
  // ==================================================

  Future<void> _translateOriginal() async {
    if (!_ready || _translating || _saving || _editing || _photoOpen) {
      return;
    }

    final text = _originalText.trim();

    if (text.isEmpty) {
      _showMessage('Belum ada teks untuk diterjemahkan.');

      return;
    }

    final translator = widget.translator;

    if (translator == null) {
      _showMessage('Model penerjemahan belum terhubung.');

      return;
    }

    final generation = ++_translationGeneration;

    setState(() {
      _translating = true;

      _translationError = null;

      _translatedText = '';
    });

    try {
      await _stopAudio();

      if (!mounted || generation != _translationGeneration) {
        return;
      }

      final result = (await translator(text, _sourceCode, _targetCode)).trim();

      if (!mounted || generation != _translationGeneration) {
        return;
      }

      if (result.isEmpty) {
        throw StateError('Hasil terjemahan kosong.');
      }

      setState(() {
        _translatedText = result;

        _translating = false;
      });

      if (SettingsStore.notifier.value.autoPlayAudio && _canPlayAudio) {
        unawaited(_playAudio(text: result, isOriginal: false, automatic: true));
      }
    } catch (error) {
      debugPrint('Gagal menerjemahkan hasil OCR: $error');

      if (mounted && generation == _translationGeneration) {
        setState(() {
          _translationError = 'Terjemahan gagal. Silakan coba lagi.';
        });
      }
    } finally {
      if (mounted && generation == _translationGeneration) {
        setState(() {
          _translating = false;
        });
      }
    }
  }

  // ==================================================
  // SALIN TEKS ASLI
  //
  // Dapat digunakan meskipun model
  // penerjemahan belum terhubung.
  // ==================================================

  Future<void> _copyOriginal() async {
    final text = _originalText.trim();

    if (text.isEmpty) return;

    try {
      await Clipboard.setData(ClipboardData(text: text));

      if (!mounted) return;

      _showMessage('Teks hasil OCR berhasil disalin.');
    } catch (error) {
      debugPrint('Gagal menyalin teks OCR: $error');

      _showMessage('Teks hasil OCR gagal disalin.');
    }
  }

  // ==================================================
  // MEMILIH KATA DARI HASIL OCR
  // ==================================================

  List<String> get _scannedWords {
    final words = <String>[];

    final unique = <String>{};

    final matches = RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿ]+').allMatches(_originalText);

    for (final match in matches) {
      final word = match.group(0)!.toLowerCase();

      if (word.length < 3) {
        continue;
      }

      if (!unique.add(word)) {
        continue;
      }

      words.add(word);

      // Maksimal tiga kata seperti desain.

      if (words.length == 3) {
        break;
      }
    }

    return words;
  }

  String _getMeaning(String word) {
    final normalized = word.toLowerCase().trim();

    for (final entry in _wordMeanings.entries) {
      if (entry.key.toLowerCase().trim() == normalized) {
        return entry.value.trim();
      }
    }

    return '';
  }

  // ==================================================
  // SIMPAN SATU KATA
  // ==================================================

  Future<void> _saveWord(String word) async {
    if (_saving || !_ready || _editing) {
      return;
    }

    final meaning = _getMeaning(word);

    if (meaning.isEmpty) {
      _showMessage(
        'Arti kata belum tersedia. '
        'Menunggu sistem penerjemahan.',
      );

      return;
    }

    if (_isSaved(word, meaning)) {
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      final added = await _persistPair(word, meaning);

      if (!mounted) return;

      _showMessage(
        added
            ? '"$word" berhasil disimpan ke Library.'
            : 'Kata sudah disimpan.',
      );
    } catch (error) {
      debugPrint('Gagal menyimpan kosakata OCR: $error');

      _showMessage('Gagal menyimpan kosakata.');
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  // ==================================================
  // SIMPAN SEMUA KATA
  // ==================================================

  Future<void> _saveAllWords() async {
    if (_saving || !_ready || _editing) {
      return;
    }

    final availableWords = _scannedWords.where((word) {
      final meaning = _getMeaning(word);

      return meaning.isNotEmpty && !_isSaved(word, meaning);
    }).toList();

    if (availableWords.isEmpty) {
      _showMessage('Belum ada kosakata baru untuk disimpan.');

      return;
    }

    setState(() {
      _saving = true;
    });

    int count = 0;

    try {
      for (final word in availableWords) {
        if (!mounted) return;

        final meaning = _getMeaning(word);

        if (await _persistPair(word, meaning)) {
          count++;
        }
      }

      _showMessage(
        count == 0
            ? 'Semua kata sudah disimpan.'
            : '$count kata berhasil disimpan.',
      );
    } catch (error) {
      debugPrint('Gagal menyimpan semua kosakata: $error');

      _showMessage(
        '$count kata berhasil disimpan. '
        'Ada kata yang gagal disimpan.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  // ==================================================
  // SIMPAN HASIL TERJEMAHAN
  // ==================================================

  Future<void> _saveSentence() async {
    if (_saving || !_ready || _sentenceSaved || _editing || _translating) {
      return;
    }

    if (!_hasTranslation || !_hasOriginalText) {
      _showMessage(
        'Terjemahan belum tersedia. '
        'Menunggu model penerjemahan.',
      );

      return;
    }

    final source = _originalText;

    final target = _translatedText;

    setState(() {
      _saving = true;
    });

    try {
      final added = await _persistPair(source, target);

      if (!mounted) return;

      _showMessage(
        added
            ? 'Hasil scan berhasil disimpan ke Library.'
            : 'Hasil scan sudah disimpan.',
      );
    } catch (error) {
      debugPrint('Gagal menyimpan hasil OCR: $error');

      _showMessage('Gagal menyimpan hasil terjemahan.');
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  // ==================================================
  // SALIN HASIL TERJEMAHAN
  // ==================================================

  Future<void> _copyTranslation() async {
    final text = _translatedText.trim();

    if (text.isEmpty) {
      return;
    }

    try {
      await Clipboard.setData(ClipboardData(text: text));

      if (!mounted) return;

      _showMessage('Terjemahan berhasil disalin.');
    } catch (error) {
      debugPrint('Gagal menyalin terjemahan OCR: $error');

      _showMessage('Terjemahan gagal disalin.');
    }
  }

  // ==================================================
  // BAGIKAN HASIL TERJEMAHAN
  // ==================================================

  Future<void> _shareTranslation() async {
    if (!_hasTranslation) {
      return;
    }

    final text =
        'Teks asli:\n'
        '$_originalText\n\n'
        'Terjemahan:\n'
        '$_translatedText';

    final renderObject = context.findRenderObject();

    Rect? shareOrigin;

    if (renderObject is RenderBox && renderObject.hasSize) {
      shareOrigin = renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }

    try {
      await _stopAudio();

      if (!mounted) return;

      await SharePlus.instance.share(
        ShareParams(text: text, sharePositionOrigin: shareOrigin),
      );
    } catch (error) {
      debugPrint('Gagal membagikan terjemahan OCR: $error');

      _showMessage('Gagal membagikan terjemahan.');
    }
  }

  // ==================================================
  // VALIDASI FOTO
  // ==================================================

  bool _photoExists(String? path) {
    if (kIsWeb || path == null || path.trim().isEmpty) {
      return false;
    }

    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  // ==================================================
  // OPEN PHOTO PREVIEW
  //
  // Foto dibuka secara penuh.
  // Mendukung zoom dan pan.
  //
  // Tidak mengubah foto asli.
  // ==================================================

  Future<void> _openPhotoPreview() async {
    if (_photoOpen || _editing || _saving) {
      return;
    }

    final path = widget.imagePath;

    if (path == null || !_photoExists(path)) {
      _showMessage('Foto asli tidak tersedia.');

      return;
    }

    setState(() {
      _photoOpen = true;
    });

    try {
      await _stopAudio();

      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _OcrPhotoPreview(imagePath: path),
        ),
      );
    } catch (error) {
      debugPrint('Gagal membuka preview foto OCR: $error');

      _showMessage('Foto tidak dapat dibuka.');
    } finally {
      if (mounted) {
        setState(() {
          _photoOpen = false;
        });
      }
    }
  }

  // ==================================================
  // TOMBOL IKON
  // ==================================================

  Widget _circleButton({
    required IconData icon,
    required VoidCallback? onPressed,
    required String tooltip,
    bool white = false,
  }) {
    final enabled = onPressed != null;

    final iconColor = white ? Colors.white : colors.primary;

    return Material(
      shape: const CircleBorder(),
      color: white
          ? Colors.white.withValues(alpha: enabled ? 0.18 : 0.09)
          : colors.selected,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(
          icon,
          color: enabled ? iconColor : iconColor.withValues(alpha: 0.40),
          size: 22,
        ),
      ),
    );
  }

  // ==================================================
  // HEADER
  // ==================================================

  Widget _buildHeader() {
    final source = widget.sourceLabel?.trim();

    return Row(
      children: [
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: _saving || _editing || _photoOpen ? null : _goBack,
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              width: 49,
              height: 49,
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: colors.ink,
                size: 22,
              ),
            ),
          ),
        ),

        const SizedBox(width: 14),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hasil Terjemahan',
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                source == null || source.isEmpty
                    ? 'Dari hasil scan'
                    : 'Dari hasil scan $source',
                style: TextStyle(color: colors.muted, fontSize: 13),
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
  // FALLBACK PREVIEW OCR
  // ==================================================

  Widget _buildTextPreview() {
    return Center(
      child: Container(
        width: 230,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          _originalText.isEmpty ? 'Belum ada hasil scan.' : _originalText,
          maxLines: 5,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  // ==================================================
  // PREVIEW FOTO ASLI ATAU TEKS OCR
  //
  // Desain dan ukuran preview asli
  // tetap dipertahankan.
  //
  // Ketuk foto untuk membuka preview
  // dengan zoom dan pan.
  // ==================================================

  Widget _buildPhotoPreview() {
    final path = widget.imagePath;

    final hasPhoto = _photoExists(path);

    return GestureDetector(
      onTap: hasPhoto ? _openPhotoPreview : null,
      child: Container(
        width: double.infinity,
        height: 185,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFF252C50),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Stack(
          children: [
            if (hasPhoto && path != null)
              Positioned.fill(
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return _buildTextPreview();
                  },
                ),
              )
            else
              _buildTextPreview(),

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

            if (_hasOriginalText)
              Positioned(
                top: 14,
                right: 14,
                child: _photoLabel(
                  title: 'Terbaca',
                  color: colors.successBackground,
                  textColor: colors.success,
                  icon: Icons.check_rounded,
                ),
              ),

            // ======================================
            // TOMBOL ZOOM FOTO
            // ======================================
            if (hasPhoto)
              Positioned(
                right: 14,
                bottom: 14,
                child: Material(
                  color: const Color(0xFF202745).withValues(alpha: 0.90),
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Perbesar foto',
                    onPressed: _openPhotoPreview,
                    icon: const Icon(
                      Icons.zoom_in_rounded,
                      color: Colors.white,
                      size: 25,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ==================================================
  // PILIHAN BAHASA
  //
  // English -> Indonesia.
  //
  // Desain language bar tetap dipertahankan.
  // Ikon tukar diubah menjadi arah panah.
  // ==================================================

  Widget _buildLanguageBar() {
    return Container(
      height: 59,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Center(
              child: Text(
                _sourceLanguage,
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),

          Tooltip(
            message: 'Arah bahasa tetap English ke Indonesia',
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: colors.selected,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.arrow_forward_rounded,
                color: colors.primary,
                size: 25,
              ),
            ),
          ),

          Expanded(
            child: Center(
              child: Text(
                _targetLanguage,
                style: TextStyle(
                  color: colors.ink,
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
  //
  // Penambahan:
  // - Edit teks OCR.
  // - Salin teks asli.
  // - Status teks telah dikoreksi.
  //
  // Desain kartu asli tetap dipertahankan.
  // ==================================================

  Widget _buildOriginalCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(27),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _sourceLanguage.toUpperCase(),
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),

              // ==================================
              // STATUS TEKS DIKOREKSI
              // ==================================
              if (_textEdited)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.successBackground,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'Diedit',
                    style: TextStyle(
                      color: colors.success,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),

              // ==================================
              // TOMBOL EDIT
              // ==================================
              IconButton(
                tooltip: 'Edit teks OCR',
                onPressed: !_ready || _saving || _editing
                    ? null
                    : _editOriginalText,
                style: IconButton.styleFrom(backgroundColor: colors.selected),
                icon: Icon(
                  Icons.edit_outlined,
                  color: !_ready || _saving || _editing
                      ? colors.inactive
                      : colors.primary,
                  size: 19,
                ),
              ),
            ],
          ),

          const SizedBox(height: 13),

          // ======================================
          // TEKS OCR
          // ======================================
          SelectableText(
            _originalText.isEmpty
                ? 'Tidak ada teks yang terbaca.'
                : _originalText,
            style: TextStyle(
              color: colors.ink,
              fontSize: 17,
              fontWeight: FontWeight.w600,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 16),

          Row(
            children: [
              // ==================================
              // AUDIO TEKS ASLI
              // ==================================

              _circleButton(
                icon: _speaking && _speakingOriginal
                    ? Icons.stop_rounded
                    : Icons.volume_up_rounded,
                tooltip: _speaking && _speakingOriginal
                    ? 'Hentikan audio'
                    : 'Dengarkan teks asli',
                onPressed: !_hasOriginalText || !_ready
                    ? null
                    : _toggleOriginalAudio,
              ),

              const SizedBox(width: 10),

              // ==================================
              // SALIN TEKS ASLI
              // ==================================
              _circleButton(
                icon: Icons.copy_rounded,
                tooltip: 'Salin teks asli',
                onPressed: _hasOriginalText ? _copyOriginal : null,
              ),

              const Spacer(),
            ],
          ),
        ],
      ),
    );
  }

  // ==================================================
  // TRANSLATION LOADING
  // ==================================================

  Widget _buildTranslationLoading() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),

          SizedBox(height: 15),

          Text(
            'Menerjemahkan...',
            style: TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),

          SizedBox(height: 7),

          Text(
            'Sedang memproses teks hasil OCR.',
            style: TextStyle(
              color: Color(0xFFE4E8FF),
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  // ==================================================
  // TRANSLATION EMPTY / ERROR STATE
  // ==================================================

  Widget _buildTranslationUnavailable() {
    final error = _translationError;

    final hasTranslator = widget.translator != null;

    final title = error != null
        ? 'Terjemahan gagal'
        : !_hasOriginalText
        ? 'Belum ada teks'
        : hasTranslator
        ? 'Siap diterjemahkan'
        : 'Terjemahan belum tersedia';

    final description =
        error ??
        (!_hasOriginalText
            ? 'Edit teks hasil OCR atau lakukan '
                  'scan kembali.'
            : hasTranslator
            ? 'Tekan Terjemahkan untuk '
                  'memproses teks hasil OCR.'
            : _textEdited
            ? 'Teks OCR telah diperbarui. '
                  'Hasil terjemahan baru akan '
                  'tersedia setelah model '
                  'penerjemahan terhubung.'
            : 'Teks sudah berhasil dibaca. '
                  'Hasil terjemahan akan muncul '
                  'setelah model penerjemahan '
                  'terhubung.');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          error != null
              ? Icons.error_outline_rounded
              : hasTranslator
              ? Icons.translate_rounded
              : Icons.hourglass_top_rounded,
          color: Colors.white,
          size: 29,
        ),

        const SizedBox(height: 12),

        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),

        const SizedBox(height: 9),

        Text(
          description,
          style: const TextStyle(
            color: Color(0xFFE4E8FF),
            fontSize: 13,
            height: 1.5,
          ),
        ),

        // Tombol terjemahkan hanya tersedia
        // jika callback model asli diberikan.
        if (hasTranslator && _hasOriginalText) ...[
          const SizedBox(height: 15),

          FilledButton.icon(
            onPressed: !_ready || _saving || _editing || _translating
                ? null
                : _translateOriginal,
            icon: Icon(
              error != null ? Icons.refresh_rounded : Icons.translate_rounded,
              size: 19,
            ),
            label: Text(error != null ? 'Coba lagi' : 'Terjemahkan'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: colors.brandPrimary,
            ),
          ),
        ],
      ],
    );
  }

  // ==================================================
  // KARTU HASIL TERJEMAHAN + AUDIO
  //
  // Gradient asli tetap dipertahankan.
  //
  // Tombol hanya aktif jika hasil
  // terjemahan tersedia.
  // ==================================================

  Widget _buildTranslationCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.brandPrimary, colors.brandSecondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(29),
        boxShadow: [
          BoxShadow(
            color: colors.brandPrimary.withValues(alpha: 0.20),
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

          // ======================================
          // HASIL TERJEMAHAN
          // ======================================
          if (_translating)
            _buildTranslationLoading()
          else if (_hasTranslation)
            SelectableText(
              _translatedText,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.w800,
                height: 1.4,
              ),
            )
          else
            _buildTranslationUnavailable(),

          const SizedBox(height: 22),

          Row(
            children: [
              // ==================================
              // AUDIO TERJEMAHAN
              // ==================================

              _circleButton(
                icon: _speaking && !_speakingOriginal
                    ? Icons.stop_rounded
                    : Icons.volume_up_rounded,
                tooltip: _speaking && !_speakingOriginal
                    ? 'Hentikan audio'
                    : 'Dengarkan terjemahan',
                white: true,
                onPressed: !_hasTranslation || !_ready || _translating
                    ? null
                    : _toggleTranslationAudio,
              ),

              const SizedBox(width: 10),

              // ==================================
              // SALIN TERJEMAHAN
              // ==================================
              _circleButton(
                icon: Icons.copy_rounded,
                tooltip: 'Salin terjemahan',
                white: true,
                onPressed: !_hasTranslation || _translating
                    ? null
                    : _copyTranslation,
              ),

              const SizedBox(width: 10),

              // ==================================
              // BAGIKAN TERJEMAHAN
              // ==================================
              _circleButton(
                icon: Icons.ios_share_rounded,
                tooltip: 'Bagikan terjemahan',
                white: true,
                onPressed: !_hasTranslation || _translating
                    ? null
                    : _shareTranslation,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==================================================
  // KARTU KOSAKATA
  //
  // Kosakata berasal dari hasil OCR asli.
  //
  // Tidak membuat arti kata dummy.
  // ==================================================

  Widget _buildWordCard(String word) {
    final meaning = _getMeaning(word);

    final saved = _isSaved(word, meaning);

    final enabled =
        !_saving && _ready && !_editing && meaning.isNotEmpty && !saved;

    return Container(
      width: 143,
      margin: const EdgeInsets.only(right: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.topRight,
            child: Tooltip(
              message: saved
                  ? 'Sudah tersimpan'
                  : meaning.isEmpty
                  ? 'Arti belum tersedia'
                  : 'Simpan kosakata',
              child: InkWell(
                onTap: enabled ? () => _saveWord(word) : null,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: colors.selected,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    saved ? Icons.check_rounded : Icons.add_rounded,
                    color: saved || enabled ? colors.primary : colors.inactive,
                    size: 21,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          Text(
            word,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.ink,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 7),

          Text(
            meaning.isEmpty ? 'Arti belum tersedia' : meaning,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.muted, fontSize: 12, height: 1.4),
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

    final canSaveAll = !_saving && _ready && !_editing && _hasUnsavedWords;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Kata yang bisa dipelajari',
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),

            TextButton(
              onPressed: canSaveAll ? _saveAllWords : null,
              child: Text(
                _hasLearnableWords && !_hasUnsavedWords
                    ? 'Tersimpan'
                    : 'Simpan semua',
                style: TextStyle(
                  color: canSaveAll ? colors.primary : colors.inactive,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        if (words.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Belum ada kosakata hasil scan.',
              style: TextStyle(color: colors.muted),
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: words.map(_buildWordCard).toList()),
          ),
      ],
    );
  }

  // ==================================================
  // TOMBOL SCAN LAGI DAN SIMPAN
  // ==================================================

  Widget _buildBottomActions() {
    final canSaveSentence =
        !_saving &&
        _ready &&
        !_editing &&
        !_translating &&
        _hasOriginalText &&
        _hasTranslation &&
        !_sentenceSaved;

    return Row(
      children: [
        Expanded(
          flex: 4,
          child: OutlinedButton.icon(
            onPressed: _saving || _editing || _photoOpen ? null : _goBack,
            icon: const Icon(Icons.camera_alt_outlined, size: 19),
            label: const FittedBox(child: Text('Scan lagi')),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 59),
              backgroundColor: colors.surface,
              foregroundColor: colors.ink,
              side: BorderSide(color: colors.border),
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
            onPressed: canSaveSentence ? _saveSentence : null,
            icon: Icon(
              _sentenceSaved
                  ? Icons.check_rounded
                  : Icons.bookmark_border_rounded,
              size: 21,
            ),
            label: FittedBox(
              child: Text(
                _sentenceSaved
                    ? 'Tersimpan'
                    : _saving
                    ? 'Menyimpan...'
                    : 'Simpan ke Kosakata',
              ),
            ),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 59),
              foregroundColor: Colors.white,
              backgroundColor: colors.brandPrimary,
              disabledBackgroundColor: colors.disabled,
              disabledForegroundColor: colors.white.withValues(alpha: 0.75),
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
  //
  // Desain asli tetap dipertahankan.
  // ==================================================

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
      padding: const EdgeInsets.fromLTRB(8, 9, 8, 8),
      color: colors.surface,
      child: Row(
        children: List.generate(5, (index) {
          final active = index == 1;

          return Expanded(
            child: InkWell(
              onTap: _saving || _editing || _photoOpen
                  ? null
                  : () async {
                      await _stopAudio();

                      if (!mounted) {
                        return;
                      }

                      openTab(context, index);
                    },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 34,
                    decoration: BoxDecoration(
                      color: active ? colors.selected : Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      icons[index],
                      color: active ? colors.primary : colors.muted,
                      size: 22,
                    ),
                  ),

                  const SizedBox(height: 5),

                  FittedBox(
                    child: Text(
                      labels[index],
                      style: TextStyle(
                        color: active ? colors.primary : colors.muted,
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
        backgroundColor: colors.background,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 25),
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

  // ==================================================
  // DISPOSE
  // ==================================================

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    LearningStore.changes.removeListener(_onWordsChanged);

    _audioGeneration++;

    _loadGeneration++;

    _translationGeneration++;

    unawaited(_tts.stop().then<void>((_) {}, onError: (Object _) {}));

    super.dispose();
  }
}

// ====================================================
// OCR EDIT DIALOG
//
// Dialog untuk mengoreksi teks hasil OCR.
//
// Controller dikelola oleh dialog sendiri.
// Controller dihapus saat dialog dihancurkan.
//
// Tidak menyimpan perubahan jika pengguna
// menekan tombol Batal.
// ====================================================

class _OcrEditDialog extends StatefulWidget {
  final String initialText;

  const _OcrEditDialog({required this.initialText});

  @override
  State<_OcrEditDialog> createState() => _OcrEditDialogState();
}

class _OcrEditDialogState extends State<_OcrEditDialog> {
  // ==================================================
  // CONTROLLER
  // ==================================================

  late final TextEditingController _controller;

  String? _error;

  // ==================================================
  // LIFECYCLE
  // ==================================================

  @override
  void initState() {
    super.initState();

    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();

    super.dispose();
  }

  // ==================================================
  // SIMPAN PERUBAHAN TEKS
  // ==================================================

  void _submit() {
    final text = _controller.text.trim();

    if (text.isEmpty) {
      setState(() {
        _error = 'Teks tidak boleh kosong.';
      });

      return;
    }

    Navigator.of(context).pop(text);
  }

  // ==================================================
  // RESTORE OCR TEXT
  // ==================================================

  void _restoreText() {
    _controller.text = widget.initialText;

    setState(() {
      _error = null;
    });
  }

  // ==================================================
  // DIALOG UI
  // ==================================================

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return AlertDialog(
      backgroundColor: colors.surface,
      surfaceTintColor: colors.transparent,
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
      title: Text(
        'Edit teks OCR',
        style: TextStyle(
          color: colors.ink,
          fontSize: 21,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Perbaiki kata atau kalimat '
              'yang salah terbaca dari hasil scan.',
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.5),
            ),

            const SizedBox(height: 18),

            TextField(
              controller: _controller,
              minLines: 5,
              maxLines: 9,
              autofocus: true,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              style: TextStyle(color: colors.ink, fontSize: 15, height: 1.5),
              decoration: InputDecoration(
                labelText: 'Teks Bahasa Inggris',
                hintText: 'Masukkan teks OCR',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_error != null) {
                  setState(() {
                    _error = null;
                  });
                }
              },
            ),

            const SizedBox(height: 10),

            TextButton.icon(
              onPressed: _restoreText,
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('Reset perubahan'),
              style: TextButton.styleFrom(foregroundColor: colors.primary),
            ),

            const SizedBox(height: 7),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.infoBackground,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: colors.info,
                    size: 19,
                  ),

                  const SizedBox(width: 9),

                  Expanded(
                    child: Text(
                      'Jika teks diubah, hasil '
                      'terjemahan sebelumnya akan '
                      'dibersihkan agar tidak '
                      'menampilkan arti yang salah.',
                      style: TextStyle(
                        color: colors.ink,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: Text('Batal', style: TextStyle(color: colors.muted)),
        ),

        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.brandPrimary,
            foregroundColor: colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

// ====================================================
// OCR PHOTO PREVIEW
//
// Menampilkan foto asli secara penuh.
//
// Fitur:
// - Pinch to zoom.
// - Pan atau geser foto.
// - Tombol zoom in.
// - Tombol zoom out.
// - Reset zoom.
//
// Tidak membutuhkan dependency tambahan.
// Menggunakan InteractiveViewer bawaan Flutter.
// ====================================================

class _OcrPhotoPreview extends StatefulWidget {
  final String imagePath;

  const _OcrPhotoPreview({required this.imagePath});

  @override
  State<_OcrPhotoPreview> createState() => _OcrPhotoPreviewState();
}

class _OcrPhotoPreviewState extends State<_OcrPhotoPreview> {
  // ==================================================
  // CONTROLLER
  // ==================================================

  final TransformationController _transformationController =
      TransformationController();

  // ==================================================
  // STATE
  // ==================================================

  static const double _minZoom = 1.0;

  static const double _maxZoom = 5.0;

  double _zoom = 1.0;

  // ==================================================
  // LIFECYCLE
  // ==================================================

  @override
  void initState() {
    super.initState();

    _transformationController.addListener(_onZoomChanged);
  }

  @override
  void dispose() {
    _transformationController.removeListener(_onZoomChanged);

    _transformationController.dispose();

    super.dispose();
  }

  // ==================================================
  // ZOOM LISTENER
  // ==================================================

  void _onZoomChanged() {
    if (!mounted) return;

    final scale = _transformationController.value.getMaxScaleOnAxis();

    if ((_zoom - scale).abs() < 0.001) {
      return;
    }

    setState(() {
      _zoom = scale;
    });
  }

  // ==================================================
  // CHANGE ZOOM
  // ==================================================

  void _changeZoom(double amount) {
    final scale = (_zoom + amount).clamp(_minZoom, _maxZoom).toDouble();

    if (scale <= _minZoom) {
      _resetZoom();

      return;
    }

    final factor = scale / _zoom;

    final matrix = _transformationController.value.clone();

    // Mempertahankan transformasi pan yang
    // sedang digunakan ketika zoom berubah.

    matrix.multiply(Matrix4.diagonal3Values(factor, factor, 1.0));

    _transformationController.value = matrix;
  }

  // ==================================================
  // RESET ZOOM
  // ==================================================

  void _resetZoom() {
    _transformationController.value = Matrix4.identity();
  }

  // ==================================================
  // PHOTO ERROR
  // ==================================================

  Widget _buildPhotoError() {
    final colors = context.appColors;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_outlined, color: colors.muted, size: 55),

            const SizedBox(height: 16),

            Text(
              'Foto tidak dapat dibuka',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.ink,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              'Foto mungkin sudah tidak tersedia '
              'pada penyimpanan perangkat.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  // ==================================================
  // ZOOM CONTROL
  // ==================================================

  Widget _buildZoomControls() {
    final colors = context.appColors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: colors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Perkecil foto',
            onPressed: _zoom > _minZoom ? () => _changeZoom(-0.25) : null,
            icon: const Icon(Icons.remove_rounded),
          ),

          GestureDetector(
            onTap: _resetZoom,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '${(_zoom * 100).round()}%',
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),

          IconButton(
            tooltip: 'Perbesar foto',
            onPressed: _zoom < _maxZoom ? () => _changeZoom(0.25) : null,
            icon: const Icon(Icons.add_rounded),
          ),

          Container(width: 1, height: 24, color: colors.border),

          IconButton(
            tooltip: 'Reset zoom',
            onPressed: _resetZoom,
            icon: const Icon(Icons.restart_alt_rounded),
          ),
        ],
      ),
    );
  }

  // ==================================================
  // PHOTO PREVIEW UI
  // ==================================================

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        foregroundColor: colors.ink,
        surfaceTintColor: colors.transparent,
        title: const Text(
          'Foto asli',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Reset zoom',
            onPressed: _resetZoom,
            icon: const Icon(Icons.restart_alt_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 85),
                child: InteractiveViewer(
                  transformationController: _transformationController,
                  minScale: _minZoom,
                  maxScale: _maxZoom,
                  panEnabled: true,
                  scaleEnabled: true,
                  child: Center(
                    child: kIsWeb
                        ? _buildPhotoError()
                        : Image.file(
                            File(widget.imagePath),
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) {
                              return _buildPhotoError();
                            },
                          ),
                  ),
                ),
              ),
            ),

            Positioned(
              bottom: 20,
              left: 12,
              right: 12,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildZoomControls(),

                  const SizedBox(height: 10),

                  Text(
                    'Cubit untuk memperbesar, '
                    'geser untuk melihat foto.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
