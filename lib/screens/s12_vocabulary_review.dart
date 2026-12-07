import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../nav.dart';
import '../services/learning_store.dart';
import '../services/settings_store.dart';
import '../theme/theme_extensions.dart';

import 's13_vocabulary.dart';

// ==============================================
// LASTSEEN - VOCABULARY REVIEW
// ==============================================
//
// FITUR:
// - Menggunakan LearningStore.
// - Tidak menggunakan data dummy.
// - Target mengikuti pilihan pengguna.
// - Statistik berdasarkan aktivitas nyata.
// - Pelafalan menggunakan Flutter TTS.
// - Auto Play Audio mengikuti SettingsStore.
// - Kecepatan TTS mengikuti SettingsStore.
// - Mendukung Light Mode dan Dark Mode.
//
// UPDATE UX:
// - Kata Inggris dan arti Indonesia langsung tampil.
// - Tidak perlu menekan Lihat Jawaban.
// - Tidak perlu membalik Flashcard.
// - Simbol IPA disembunyikan dari tampilan.
// - Data pronunciation tetap disimpan.
// - Audio Inggris dan Indonesia terpisah.
// - Contoh kalimat langsung tampil jika tersedia.
// - Tombol Lagi, Sulit, dan Hafal langsung tersedia.
// - Animasi pergantian kosakata dipertahankan.
//
// UPDATE STABILITAS:
// - Pencegahan audio bertabrakan.
// - Validasi sesi audio asynchronous.
// - Pencegahan navigasi ganda.
// - Penghentian audio saat halaman tidak aktif.
// - Sinkronisasi LearningStore diperkuat.
// - Menangani perubahan data saat menyimpan.
//
// Tidak mengubah LearningStore dan SettingsStore.
// Tidak menggunakan model AI atau backend.
// ==============================================

class S12VocabularyReview extends StatefulWidget {
  final int initialFilter;

  const S12VocabularyReview({super.key, this.initialFilter = 0});

  @override
  State<S12VocabularyReview> createState() => _S12VocabularyReviewState();
}

class _S12VocabularyReviewState extends State<S12VocabularyReview>
    with WidgetsBindingObserver {
  // ==========================================
  // SISTEM TEMA TERPUSAT
  // ==========================================

  AppThemeColors get colors => context.appColors;

  // ==========================================
  // CONTROLLER
  // ==========================================

  final FlutterTts _flutterTts = FlutterTts();

  // ==========================================
  // STATE DATA BELAJAR
  // ==========================================

  LearningSnapshot? _data;

  bool _loading = true;
  bool _saving = false;
  bool _pickerOpen = false;
  bool _loadFailed = false;

  bool _visible = true;
  bool _appActive = true;

  bool _openingLibrary = false;
  bool _navigationBusy = false;
  bool _allowExit = false;

  bool _reloadPending = false;

  late int _selectedFilter;

  int _currentIndex = 0;
  int _loadGeneration = 0;

  Timer? _reloadTimer;

  // ==========================================
  // STATE AUDIO
  //
  // Bahasa audio dibedakan agar tombol
  // speaker Inggris dan Indonesia memiliki
  // indikator pemutaran masing-masing.
  // ==========================================

  bool _speaking = false;

  String? _speakingLanguage;

  int _speechGeneration = 0;

  int _autoSpeechGeneration = 0;

  String? _lastAutoSpeechKey;

  // ==========================================
  // ANTREAN OPERASI AUDIO
  //
  // Operasi stop dan konfigurasi TTS
  // dijalankan secara berurutan.
  //
  // Pemutaran audio tidak menahan antrean,
  // sehingga pengguna tetap dapat menghentikan
  // audio atau mengganti kosakata.
  // ==========================================

  Future<void> _audioQueue = Future<void>.value();

  Future<void> _queueAudio(Future<void> Function() operation) {
    final result = _audioQueue.then<void>((_) => operation());

    _audioQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Operasi audio gagal: $error');
      },
    );

    return result;
  }

  // ==========================================
  // VALIDASI HALAMAN AKTIF
  // ==========================================

  bool get _isPageActive {
    if (!mounted || !_visible || !_appActive) {
      return false;
    }

    return ModalRoute.of(context)?.isCurrent ?? true;
  }

  // ==========================================
  // VALIDASI INTERAKSI
  // ==========================================

  bool get _interactionLocked {
    return _saving || _pickerOpen || _openingLibrary || _navigationBusy;
  }

  bool get _canInteract {
    return _isPageActive && !_interactionLocked && !_loading && !_loadFailed;
  }

  // ==========================================
  // VALIDASI AUDIO
  // ==========================================

  bool get _canPlayAudio {
    return _canInteract && _data?.dailyGoal != null && _currentWord != null;
  }

  // ==========================================
  // IDENTITAS KOSAKATA AKTIF
  //
  // Menggunakan ID, kata, dan arti.
  // Jika isi kosakata diedit, identitas
  // audio juga dianggap berubah.
  // ==========================================

  String? _wordKey(StudyWord? word) {
    if (word == null) return null;

    return '${word.id}\u0000'
        '${word.word}\u0000'
        '${word.meaning}';
  }

  // ==========================================
  // AUTO PLAY AUDIO
  //
  // Karena Inggris dan Indonesia langsung
  // tampil, Auto Play membaca kata Inggris.
  //
  // Audio Indonesia tetap dapat diputar
  // melalui tombol speaker Indonesia.
  //
  // Kata yang sama tidak otomatis diputar
  // berulang hanya karena data dimuat ulang.
  // ==========================================

  void _scheduleAutoSpeech({bool force = false}) {
    final generation = ++_autoSpeechGeneration;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          generation != _autoSpeechGeneration ||
          !_canPlayAudio ||
          !SettingsStore.notifier.value.autoPlayAudio) {
        return;
      }

      final word = _currentWord;

      if (word == null || _speaking) {
        return;
      }

      final key = _wordKey(word);

      if (!force && key == _lastAutoSpeechKey) {
        return;
      }

      _lastAutoSpeechKey = key;

      unawaited(_speakWord(word, language: 'en-US', automatic: true));
    });
  }

  // ==========================================
  // LIFECYCLE
  // ==========================================

  @override
  void initState() {
    super.initState();

    _selectedFilter = widget.initialFilter.clamp(0, 2).toInt();

    final lifecycle = WidgetsBinding.instance.lifecycleState;

    _appActive = lifecycle == null || lifecycle == AppLifecycleState.resumed;

    WidgetsBinding.instance.addObserver(this);

    LearningStore.changes.addListener(_onLearningChanged);

    SettingsStore.notifier.addListener(_onSettingsChanged);

    unawaited(_reload());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final visible = TickerMode.valuesOf(context).enabled;

    if (_visible != visible) {
      _visible = visible;

      if (!visible) {
        unawaited(_stopSpeaking());
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _visible && !_interactionLocked) {
            unawaited(_reload());
          }
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;

    if (_appActive) {
      if (!_interactionLocked) {
        unawaited(_reload());
      } else {
        _reloadPending = true;
      }
    } else {
      // Termasuk paused, inactive,
      // hidden, dan detached.

      unawaited(_stopSpeaking());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    LearningStore.changes.removeListener(_onLearningChanged);

    SettingsStore.notifier.removeListener(_onSettingsChanged);

    _reloadTimer?.cancel();

    _loadGeneration++;
    _speechGeneration++;
    _autoSpeechGeneration++;

    // Hentikan audio setelah operasi konfigurasi
    // sebelumnya selesai atau dibatalkan.

    unawaited(
      _queueAudio(() async {
        try {
          await _flutterTts.stop();
        } catch (_) {
          // Audio tidak mengganggu disposal.
        }
      }),
    );

    super.dispose();
  }

  // ==========================================
  // SINKRONISASI SETTINGS
  //
  // Auto Play tidak dijalankan jika pengguna
  // telah menonaktifkannya.
  //
  // Speech rate terbaru dibaca sebelum
  // setiap pemutaran audio.
  // ==========================================

  void _onSettingsChanged() {
    if (!mounted) return;

    final settings = SettingsStore.notifier.value;

    if (!settings.autoPlayAudio) {
      _autoSpeechGeneration++;
      _lastAutoSpeechKey = null;
    }
  }

  // ==========================================
  // SINKRONISASI LEARNING STORE
  // ==========================================

  void _onLearningChanged() {
    if (!mounted) return;

    if (_interactionLocked) {
      _reloadPending = true;
      return;
    }

    _reloadTimer?.cancel();

    _reloadTimer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted) return;

      if (_interactionLocked) {
        _reloadPending = true;
        return;
      }

      unawaited(_reload());
    });
  }

  // ==========================================
  // PROSES RELOAD TERTUNDA
  //
  // Perubahan LearningStore selama proses
  // review atau navigasi tidak diabaikan.
  // ==========================================

  Future<void> _flushPendingReload() async {
    if (!mounted || _interactionLocked || !_reloadPending) {
      return;
    }

    _reloadPending = false;

    await _reload();
  }

  // ==========================================
  // MEMUAT DATA PENGGUNA
  // ==========================================

  Future<bool> _reload({
    bool preserveCurrentWord = true,
    bool autoSpeech = true,
  }) async {
    if (!mounted) return false;

    final generation = ++_loadGeneration;

    try {
      final snapshot = await LearningStore.load();

      if (!mounted || generation != _loadGeneration) {
        return false;
      }

      // Ambil kartu aktif saat hasil load tiba.
      // Mencegah reload mengembalikan pengguna
      // ke kartu sebelumnya saat berganti kartu.

      final previousWord = _currentWord;

      final previousKey = _wordKey(previousWord);

      final previousGoal = _data?.dailyGoal;

      setState(() {
        _data = snapshot;
        _loading = false;
        _loadFailed = false;

        final words = _filteredWords;

        if (words.isEmpty) {
          _currentIndex = 0;
          return;
        }

        if (preserveCurrentWord && previousWord != null) {
          final existingIndex = words.indexWhere(
            (word) => word.id == previousWord.id,
          );

          if (existingIndex >= 0) {
            _currentIndex = existingIndex;
          } else {
            _currentIndex = _currentIndex.clamp(0, words.length - 1).toInt();
          }
        } else {
          _currentIndex = _currentIndex.clamp(0, words.length - 1).toInt();
        }
      });

      final currentKey = _wordKey(_currentWord);

      final wordChanged = currentKey != previousKey;

      final goalChanged = previousGoal != _data?.dailyGoal;

      if (wordChanged || goalChanged) {
        _lastAutoSpeechKey = null;

        await _stopSpeaking();

        if (!mounted || generation != _loadGeneration) {
          return false;
        }
      }

      if (autoSpeech && !_interactionLocked && _data?.dailyGoal != null) {
        _scheduleAutoSpeech();
      }

      return mounted && generation == _loadGeneration;
    } catch (error) {
      debugPrint('Gagal memuat kosakata: $error');

      if (!mounted || generation != _loadGeneration) {
        return false;
      }

      setState(() {
        _loading = false;
        _loadFailed = true;
      });

      await _stopSpeaking();

      if (mounted && generation == _loadGeneration && _isPageActive) {
        _showMessage(
          'Gagal memuat kosakata. '
          'Silakan coba lagi.',
        );
      }

      return false;
    }
  }

  // ==========================================
  // RETRY LOAD
  // ==========================================

  Future<void> _retryLoad() async {
    if (!mounted || _loading || _interactionLocked) {
      return;
    }

    setState(() {
      _loading = true;
      _loadFailed = false;
    });

    await _stopSpeaking();

    if (!mounted) return;

    await _reload();
  }

  // ==========================================
  // SNACKBAR
  // ==========================================

  void _showMessage(String message) {
    if (!mounted || !_isPageActive) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
  }

  // ==========================================
  // TARGET HARIAN
  //
  // Pengguna cukup memilih satu kali.
  // ==========================================

  Future<void> _chooseGoal() async {
    if (!_canInteract) return;

    setState(() {
      _pickerOpen = true;
    });

    _reloadTimer?.cancel();
    _loadGeneration++;

    try {
      final existing = await LearningStore.getDailyGoal();

      if (!mounted || !_isPageActive) {
        return;
      }

      if (existing != null) {
        await _reload(autoSpeech: false);
        return;
      }

      await _stopSpeaking();

      if (!mounted || !_isPageActive) {
        return;
      }

      final selected = await showDailyGoalPicker(context);

      if (!mounted || selected == null) {
        return;
      }

      await LearningStore.chooseGoalOnce(selected);

      if (!mounted) return;

      await _reload(autoSpeech: false);
    } catch (error) {
      debugPrint('Gagal menyimpan target belajar: $error');

      _showMessage('Gagal menyimpan target belajar.');
    } finally {
      if (mounted) {
        setState(() {
          _pickerOpen = false;
        });

        await _flushPendingReload();

        if (mounted) {
          _scheduleAutoSpeech();
        }
      }
    }
  }

  // ==========================================
  // FILTER KOSAKATA
  // ==========================================

  List<StudyWord> get _filteredWords {
    final words = _data?.words ?? const <StudyWord>[];

    if (_selectedFilter == 1) {
      return words.where((word) => word.level == WordLevel.review).toList();
    }

    if (_selectedFilter == 2) {
      return words.where((word) => word.level == WordLevel.mastered).toList();
    }

    return words;
  }

  // ==========================================
  // KOSAKATA AKTIF
  // ==========================================

  StudyWord? get _currentWord {
    final words = _filteredWords;

    if (words.isEmpty) {
      return null;
    }

    final index = _currentIndex.clamp(0, words.length - 1).toInt();

    return words[index];
  }

  // ==========================================
  // AUDIO SETELAH PERGANTIAN KARTU
  //
  // Batalkan audio lama sebelum menjalankan
  // Auto Play untuk kosakata yang baru.
  // ==========================================

  void _refreshCardAudio() {
    _lastAutoSpeechKey = null;

    // Stop dimasukkan ke antrean terlebih
    // dahulu. Audio baru akan menunggu
    // operasi stop sebelumnya.

    unawaited(_stopSpeaking());

    _scheduleAutoSpeech();
  }

  // ==========================================
  // GANTI FILTER
  // ==========================================

  void _changeFilter(int filter) {
    if (!_canInteract) return;

    if (filter < 0 || filter > 2 || filter == _selectedFilter) {
      return;
    }

    setState(() {
      _selectedFilter = filter;
      _currentIndex = 0;
    });

    _refreshCardAudio();
  }

  // ==========================================
  // KARTU SEBELUMNYA
  // ==========================================

  void _previousCard() {
    if (!_canInteract) return;

    final words = _filteredWords;

    if (words.length <= 1) return;

    setState(() {
      _currentIndex = (_currentIndex - 1 + words.length) % words.length;
    });

    _refreshCardAudio();
  }

  // ==========================================
  // KARTU BERIKUTNYA
  // ==========================================

  void _nextCard() {
    if (!_canInteract) return;

    final words = _filteredWords;

    if (words.length <= 1) return;

    setState(() {
      _currentIndex = (_currentIndex + 1) % words.length;
    });

    _refreshCardAudio();
  }

  // ==========================================
  // HENTIKAN AUDIO
  //
  // Batalkan sesi lama secara langsung.
  // Operasi stop dilakukan melalui antrean
  // agar tidak bertabrakan dengan audio baru.
  // ==========================================

  Future<void> _stopSpeaking() async {
    _speechGeneration++;
    _autoSpeechGeneration++;

    if (mounted && (_speaking || _speakingLanguage != null)) {
      setState(() {
        _speaking = false;
        _speakingLanguage = null;
      });
    }

    try {
      await _queueAudio(() async {
        await _flutterTts.stop();
      });
    } catch (error) {
      debugPrint('Gagal menghentikan pelafalan: $error');
    }
  }

  // ==========================================
  // VALIDASI SESI AUDIO
  //
  // Diperiksa setelah setiap operasi async.
  //
  // Audio lama tidak boleh diputar setelah:
  // - Pengguna mengganti kosakata.
  // - Pengguna mengganti filter.
  // - Pengguna membuka halaman lain.
  // - Aplikasi masuk background.
  // - Pengguna menekan speaker lain.
  // ==========================================

  bool _isSpeechCurrent({
    required int generation,
    required String wordKey,
    required bool automatic,
  }) {
    if (!mounted ||
        generation != _speechGeneration ||
        !_canPlayAudio ||
        _wordKey(_currentWord) != wordKey) {
      return false;
    }

    if (automatic && !SettingsStore.notifier.value.autoPlayAudio) {
      return false;
    }

    return true;
  }

  // ==========================================
  // RESET INDIKATOR AUDIO
  //
  // Hanya sesi audio yang masih berlaku
  // yang boleh mengubah indikator speaker.
  // ==========================================

  void _finishSpeech(int generation) {
    if (!mounted || generation != _speechGeneration) {
      return;
    }

    setState(() {
      _speaking = false;
      _speakingLanguage = null;
    });
  }

  // ==========================================
  // PEMUTARAN AUDIO
  //
  // Pemutaran ditunggu di luar antrean
  // konfigurasi agar operasi stop tetap
  // dapat berjalan ketika audio diputar.
  // ==========================================

  Future<void> _waitForSpeech({
    required Future<dynamic> playback,
    required int generation,
  }) async {
    try {
      final result = await playback;

      if (result == 0 && mounted && generation == _speechGeneration) {
        _showMessage('Pelafalan tidak dapat diputar.');
      }
    } catch (error) {
      debugPrint('Gagal memutar pelafalan: $error');

      if (mounted && generation == _speechGeneration) {
        _showMessage('Pelafalan tidak dapat diputar.');
      }
    } finally {
      _finishSpeech(generation);
    }
  }

  // ==========================================
  // TEXT TO SPEECH
  //
  // en-US = kata Bahasa Inggris.
  // id-ID = arti Bahasa Indonesia.
  //
  // Tombol speaker yang sedang aktif
  // berfungsi sebagai tombol Stop.
  //
  // Menekan speaker bahasa lain akan
  // menghentikan audio sebelumnya.
  // ==========================================

  Future<void> _speakWord(
    StudyWord word, {
    required String language,
    bool automatic = false,
  }) async {
    if (!_canPlayAudio) return;

    if (language != 'en-US' && language != 'id-ID') {
      return;
    }

    final key = _wordKey(word);

    if (key == null || key != _wordKey(_currentWord)) {
      return;
    }

    if (automatic && !SettingsStore.notifier.value.autoPlayAudio) {
      return;
    }

    // Speaker yang sama ditekan kembali:
    // hentikan audio.

    if (_speaking && _speakingLanguage == language) {
      if (!automatic) {
        await _stopSpeaking();
      }

      return;
    }

    final text = language == 'id-ID' ? word.meaning.trim() : word.word.trim();

    if (text.isEmpty) return;

    // Batalkan Auto Play yang belum berjalan
    // ketika pengguna memutar audio manual.

    _autoSpeechGeneration++;

    final generation = ++_speechGeneration;

    setState(() {
      _speaking = true;
      _speakingLanguage = language;
    });

    bool playbackStarted = false;

    bool isCurrent() {
      return _isSpeechCurrent(
        generation: generation,
        wordKey: key,
        automatic: automatic,
      );
    }

    try {
      await _queueAudio(() async {
        if (!isCurrent()) return;

        // ==================================
        // HENTIKAN AUDIO SEBELUMNYA
        // ==================================

        await _flutterTts.stop();

        if (!isCurrent()) return;

        // ==================================
        // PERIKSA KETERSEDIAAN BAHASA
        // ==================================

        final available = await _flutterTts.isLanguageAvailable(language);

        if (!isCurrent()) return;

        if (available != true) {
          _showMessage(
            language == 'id-ID'
                ? 'Pelafalan Bahasa Indonesia '
                      'belum tersedia di perangkat.'
                : 'Pelafalan Bahasa Inggris '
                      'belum tersedia di perangkat.',
          );

          return;
        }

        // ==================================
        // ATUR BAHASA
        // ==================================

        await _flutterTts.setLanguage(language);

        if (!isCurrent()) return;

        // ==================================
        // KECEPATAN SESUAI SETTINGS
        // ==================================

        await _flutterTts.setSpeechRate(
          SettingsStore.notifier.value.ttsSpeechRate,
        );

        if (!isCurrent()) return;

        // ==================================
        // KONFIGURASI AUDIO
        // ==================================

        await _flutterTts.setPitch(1.0);

        if (!isCurrent()) return;

        await _flutterTts.setVolume(1.0);

        if (!isCurrent()) return;

        await _flutterTts.awaitSpeakCompletion(true);

        if (!isCurrent()) return;

        // ==================================
        // PUTAR AUDIO
        //
        // Future pemutaran tidak ditunggu
        // di dalam antrean konfigurasi.
        // ==================================

        final playback = _flutterTts.speak(text);

        playbackStarted = true;

        unawaited(_waitForSpeech(playback: playback, generation: generation));
      });
    } catch (error) {
      debugPrint('Gagal menyiapkan pelafalan: $error');

      if (isCurrent()) {
        _showMessage('Pelafalan tidak dapat diputar.');
      }
    } finally {
      if (!playbackStarted) {
        _finishSpeech(generation);
      }
    }
  }

  // ==========================================
  // SIMPAN HASIL REVIEW
  //
  // Lagi:
  // - Status review.
  // - Ulangi kartu yang sama.
  //
  // Sulit:
  // - Status review.
  // - Lanjut kartu berikutnya.
  //
  // Hafal:
  // - Status mastered.
  // - Lanjut kartu berikutnya.
  //
  // UPDATE UX:
  // Tidak lagi memerlukan status flipped.
  // Pengguna dapat langsung menilai kosakata.
  //
  // Progres harian dicatat LearningStore.
  // ==========================================

  Future<void> _reviewWord(
    WordLevel level, {
    bool repeatImmediately = false,
  }) async {
    final word = _currentWord;

    if (!_canInteract || word == null || _data?.dailyGoal == null) {
      return;
    }

    final previousWords = _filteredWords;

    final previousIndex = _currentIndex;

    String? nextWordId;

    if (previousWords.length > 1) {
      final nextIndex = (previousIndex + 1) % previousWords.length;

      nextWordId = previousWords[nextIndex].id;
    }

    setState(() {
      _saving = true;
    });

    _reloadTimer?.cancel();

    // Batalkan hasil reload sebelumnya.

    _loadGeneration++;

    bool saved = false;

    try {
      await _stopSpeaking();

      if (!mounted) return;

      // ====================================
      // SIMPAN HASIL REVIEW AKTUAL
      // ====================================

      await LearningStore.reviewWord(wordId: word.id, level: level);

      saved = true;

      if (!mounted) return;

      // Perubahan yang sudah terjadi sebelum
      // load akan tercakup dalam snapshot ini.

      _reloadPending = false;

      final refreshed = await _reload(autoSpeech: false);

      if (!mounted || !refreshed) {
        return;
      }

      // ====================================
      // TENTUKAN KARTU SELANJUTNYA
      // ====================================

      setState(() {
        final words = _filteredWords;

        if (words.isEmpty) {
          _currentIndex = 0;
          return;
        }

        int nextIndex = -1;

        // Lagi = ulangi kartu yang sama
        // jika masih sesuai filter aktif.

        if (repeatImmediately) {
          nextIndex = words.indexWhere((item) => item.id == word.id);
        }

        // Sulit dan Hafal = lanjut
        // ke kosakata berikutnya.

        if (nextIndex < 0 && nextWordId != null) {
          nextIndex = words.indexWhere((item) => item.id == nextWordId);
        }

        if (nextIndex < 0) {
          nextIndex = previousIndex.clamp(0, words.length - 1).toInt();
        }

        _currentIndex = nextIndex;
      });
    } catch (error) {
      debugPrint('Gagal menyimpan hasil review: $error');

      _showMessage(
        'Gagal menyimpan hasil belajar. '
        'Silakan coba lagi.',
      );

      if (mounted) {
        await _reload(autoSpeech: false);
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });

        // Muat perubahan yang masuk ketika
        // penyimpanan atau reload berlangsung.

        await _flushPendingReload();

        if (mounted && saved) {
          // Ketika Lagi dipilih, Auto Play
          // boleh membaca ulang kata yang sama.

          _lastAutoSpeechKey = null;

          _scheduleAutoSpeech(force: repeatImmediately);
        }
      }
    }
  }

  // ==========================================
  // NAVIGASI KEMBALI
  //
  // Kunci navigasi sebelum operasi async.
  // Mencegah tombol Back ditekan berulang.
  // ==========================================

  Future<void> _goBack() async {
    if (!mounted || !_isPageActive || _interactionLocked) {
      return;
    }

    setState(() {
      _navigationBusy = true;
    });

    try {
      await _stopSpeaking();

      if (!mounted || !_isPageActive) {
        return;
      }

      setState(() {
        _allowExit = true;
      });

      await WidgetsBinding.instance.endOfFrame;

      if (!mounted || !_isPageActive) {
        return;
      }

      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        openTab(context, 2);
      }
    } catch (error) {
      debugPrint('Gagal kembali dari review: $error');

      _showMessage('Halaman belum dapat ditutup.');
    } finally {
      if (mounted) {
        setState(() {
          _navigationBusy = false;
          _allowExit = false;
        });

        if (_isPageActive) {
          await _flushPendingReload();
        }
      }
    }
  }

  // ==========================================
  // BUKA LIBRARY
  //
  // Status navigasi dikunci sebelum
  // menghentikan audio.
  //
  // Mencegah halaman Library terbuka
  // dua kali karena penekanan cepat.
  // ==========================================

  Future<void> _openDictionary() async {
    if (!_canInteract) return;

    setState(() {
      _openingLibrary = true;
    });

    _reloadTimer?.cancel();

    try {
      await _stopSpeaking();

      if (!mounted || !_isPageActive) {
        return;
      }

      await Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const S13Vocabulary()));

      if (!mounted) return;

      _reloadPending = false;

      await _reload(autoSpeech: false);
    } catch (error) {
      debugPrint('Gagal membuka Library: $error');

      _showMessage('Library belum dapat dibuka.');
    } finally {
      if (mounted) {
        setState(() {
          _openingLibrary = false;
        });

        await _flushPendingReload();

        if (mounted) {
          _scheduleAutoSpeech();
        }
      }
    }
  }

  // ==========================================
  // NAVIGASI TAB
  //
  // Hentikan audio sebelum pindah menu.
  // ==========================================

  Future<void> _navigateToTab(int index) async {
    if (!mounted || !_isPageActive || _interactionLocked) {
      return;
    }

    setState(() {
      _navigationBusy = true;
    });

    try {
      await _stopSpeaking();

      if (!mounted || !_isPageActive) {
        return;
      }

      openTab(context, index);
    } catch (error) {
      debugPrint('Gagal membuka menu: $error');

      _showMessage('Menu belum dapat dibuka.');
    } finally {
      if (mounted) {
        setState(() {
          _navigationBusy = false;
        });

        if (_isPageActive) {
          await _flushPendingReload();
        }
      }
    }
  }

  // ==========================================
  // HEADER
  // ==========================================

  Widget _buildHeader() {
    return Row(
      children: [
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          elevation: 2,
          shadowColor: colors.muted.withValues(alpha: 0.09),
          child: InkWell(
            onTap: _interactionLocked ? null : _goBack,
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              width: 49,
              height: 49,
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: colors.ink,
                size: 24,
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
                'Kosakata Saya',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.9,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                'Flashcard dan review adaptif',
                style: TextStyle(color: colors.muted, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // TARGET BELAJAR HARIAN
  // ==========================================

  Widget _buildDailyTarget() {
    final goal = _data?.dailyGoal;

    final today = _data?.learnedToday ?? 0;

    final progress = (_data?.progress ?? 0.0).clamp(0.0, 1.0).toDouble();

    final completed = goal != null && today >= goal;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Target hari ini',
                style: TextStyle(color: colors.muted, fontSize: 14),
              ),
            ),

            Text(
              goal == null ? 'Belum dipilih' : '$today / $goal kata',
              style: TextStyle(
                color: completed ? colors.success : colors.ink,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 9,
            backgroundColor: colors.border,
            semanticsLabel: 'Target belajar harian',
            semanticsValue: goal == null
                ? 'Belum dipilih'
                : '$today dari $goal kata',
            valueColor: AlwaysStoppedAnimation<Color>(
              completed ? colors.success : colors.primary,
            ),
          ),
        ),

        if (goal == null) ...[
          const SizedBox(height: 10),

          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _interactionLocked ? null : _chooseGoal,
              icon: const Icon(Icons.flag_rounded),
              label: const Text(
                'Pilih target belajar',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              style: TextButton.styleFrom(foregroundColor: colors.primary),
            ),
          ),
        ],

        if (completed) ...[
          const SizedBox(height: 10),

          Row(
            children: [
              Icon(Icons.check_circle_rounded, color: colors.success, size: 18),

              const SizedBox(width: 7),

              Expanded(
                child: Text(
                  'Target belajar hari ini tercapai!',
                  style: TextStyle(
                    color: colors.success,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  // ==========================================
  // TOMBOL FILTER
  // ==========================================

  Widget _filterButton({
    required int index,
    required String label,
    required int count,
  }) {
    final active = _selectedFilter == index;

    return Semantics(
      button: true,
      selected: active,
      enabled: !_interactionLocked,
      child: Material(
        color: active ? colors.brandPrimary : colors.surface,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          onTap: _interactionLocked ? null : () => _changeFilter(index),
          borderRadius: BorderRadius.circular(30),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                color: active ? colors.brandPrimary : colors.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: active ? colors.white : colors.muted,
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),

                const SizedBox(width: 7),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: active
                        ? colors.white.withValues(alpha: 0.20)
                        : colors.background,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      color: active ? colors.white : colors.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // FILTER KOSAKATA
  // ==========================================

  Widget _buildFilters() {
    final data = _data;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _filterButton(index: 0, label: 'Semua', count: data?.savedCount ?? 0),

          const SizedBox(width: 9),

          _filterButton(
            index: 1,
            label: 'Perlu Review',
            count: data?.reviewCount ?? 0,
          ),

          const SizedBox(width: 9),

          _filterButton(
            index: 2,
            label: 'Dikuasai',
            count: data?.masteredCount ?? 0,
          ),
        ],
      ),
    );
  }

  // ==========================================
  // EMPTY STATE
  //
  // Membedakan:
  // - Belum ada kosakata.
  // - Filter kosong.
  // - Belum ada kata yang dikuasai.
  // ==========================================

  Widget _buildEmptyCard() {
    final completelyEmpty = _data?.words.isEmpty ?? true;

    String title;

    String description;

    IconData icon;

    String? actionLabel;

    IconData? actionIcon;

    VoidCallback? onAction;

    if (completelyEmpty) {
      title = 'Belum ada kosakata';

      description =
          'Tambahkan kosakata yang ingin kamu '
          'pelajari untuk membuat flashcard '
          'pertamamu.';

      icon = Icons.style_outlined;

      actionLabel = 'Buka Library';

      actionIcon = Icons.menu_book_rounded;

      onAction = _openDictionary;
    } else if (_selectedFilter == 1) {
      title = 'Belum ada kata untuk direview';

      description =
          'Kosakata yang perlu diulang akan '
          'muncul di sini. Kamu bisa mempelajari '
          'koleksi kata lainnya.';

      icon = Icons.refresh_rounded;

      actionLabel = 'Lihat semua kosakata';

      actionIcon = Icons.menu_book_rounded;

      onAction = () => _changeFilter(0);
    } else if (_selectedFilter == 2) {
      title = 'Belum ada kata yang dikuasai';

      description =
          'Kata yang sudah kamu hafal akan '
          'muncul di sini setelah latihan.';

      icon = Icons.verified_outlined;

      actionLabel = 'Mulai belajar';

      actionIcon = Icons.play_arrow_rounded;

      onAction = () => _changeFilter(0);
    } else {
      title = 'Belum ada kosakata';

      description =
          'Kosakata yang kamu simpan '
          'akan muncul di sini.';

      icon = Icons.style_outlined;

      actionLabel = 'Buka Library';

      actionIcon = Icons.menu_book_rounded;

      onAction = _openDictionary;
    }

    return _buildStateCard(
      title: title,
      description: description,
      icon: icon,
      actionLabel: actionLabel,
      actionIcon: actionIcon,
      onAction: onAction,
    );
  }

  // ==========================================
  // TARGET BELUM DIPILIH
  //
  // Kosakata tersedia, tetapi pengguna
  // belum menentukan target harian.
  // ==========================================

  Widget _buildGoalRequiredCard() {
    return _buildStateCard(
      title: 'Tentukan target belajarmu',
      description:
          'Kosakata sudah tersedia. Pilih target '
          'harian untuk memulai latihan '
          'dan mencatat progres belajarmu.',
      icon: Icons.flag_rounded,
      actionLabel: 'Pilih target belajar',
      actionIcon: Icons.arrow_forward_rounded,
      onAction: _interactionLocked ? null : _chooseGoal,
    );
  }

  // ==========================================
  // ERROR STATE
  // ==========================================

  Widget _buildErrorCard() {
    return _buildStateCard(
      title: 'Kosakata belum berhasil dimuat',
      description:
          'Terjadi kendala saat membaca '
          'data belajar. Silakan coba kembali.',
      icon: Icons.sync_problem_rounded,
      actionLabel: 'Muat ulang',
      actionIcon: Icons.refresh_rounded,
      onAction: _retryLoad,
    );
  }

  // ==========================================
  // REUSABLE STATE CARD
  //
  // Desain empty state tetap dipertahankan.
  // ==========================================

  Widget _buildStateCard({
    required String title,
    required String description,
    required IconData icon,
    String? actionLabel,
    IconData? actionIcon,
    VoidCallback? onAction,
  }) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 345),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 35),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.infoBackground, colors.surface],
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: colors.border),
        boxShadow: [
          BoxShadow(
            color: colors.muted.withValues(alpha: 0.12),
            blurRadius: 23,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              color: colors.selected,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 39, color: colors.primary),
          ),

          const SizedBox(height: 23),

          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.ink,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              height: 1.3,
            ),
          ),

          const SizedBox(height: 10),

          Text(
            description,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted, fontSize: 13, height: 1.6),
          ),

          if (actionLabel != null) ...[
            const SizedBox(height: 25),

            ElevatedButton.icon(
              onPressed: _interactionLocked ? null : onAction,
              icon: Icon(actionIcon ?? Icons.arrow_forward_rounded, size: 20),
              label: Text(
                actionLabel,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.brandPrimary,
                foregroundColor: colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ==========================================
  // STATUS FLASHCARD
  // ==========================================

  String _statusLabel(WordLevel level) {
    switch (level) {
      case WordLevel.newWord:
        return 'Kata baru';

      case WordLevel.review:
        return 'Perlu review';

      case WordLevel.mastered:
        return 'Dikuasai';
    }
  }

  Color _statusColor(WordLevel level) {
    switch (level) {
      case WordLevel.newWord:
        return colors.primary;

      case WordLevel.review:
        return colors.warning;

      case WordLevel.mastered:
        return colors.success;
    }
  }

  // ==========================================
  // FLASHCARD COUNTER
  // ==========================================

  Widget _buildCardCounter() {
    final words = _filteredWords;

    if (words.isEmpty) {
      return const SizedBox.shrink();
    }

    final index = _currentIndex.clamp(0, words.length - 1).toInt();

    return Row(
      children: [
        Text(
          'Flashcard',
          style: TextStyle(
            color: colors.ink,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),

        const Spacer(),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: colors.selected,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '${index + 1} / ${words.length}',
            style: TextStyle(
              color: colors.primary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // SPEAKER BUTTON
  //
  // Speaker Inggris dan Indonesia
  // memiliki status masing-masing.
  //
  // Speaker aktif menampilkan ikon Stop.
  // ==========================================

  Widget _buildSpeakerButton(StudyWord word, {required String language}) {
    final isIndonesian = language == 'id-ID';

    final active = _speaking && _speakingLanguage == language;

    final text = isIndonesian ? word.meaning.trim() : word.word.trim();

    final languageLabel = isIndonesian ? 'Bahasa Indonesia' : 'Bahasa Inggris';

    return IconButton.filledTonal(
      tooltip: active
          ? 'Hentikan pelafalan $languageLabel'
          : 'Dengarkan pelafalan $languageLabel',
      onPressed: _interactionLocked || text.isEmpty
          ? null
          : () {
              unawaited(_speakWord(word, language: language));
            },
      style: IconButton.styleFrom(
        backgroundColor: active ? colors.brandPrimary : colors.selected,
        foregroundColor: active ? colors.white : colors.primary,
      ),
      icon: Icon(
        active ? Icons.stop_rounded : Icons.volume_up_rounded,
        size: 23,
      ),
    );
  }

  // ==========================================
  // STATUS KOSAKATA
  // ==========================================

  Widget _buildWordStatus(StudyWord word) {
    final statusColor = _statusColor(word.level);

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(25),
        ),
        child: Text(
          _statusLabel(word.level),
          style: TextStyle(
            color: statusColor,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  // ==========================================
  // BAGIAN KATA DAN TERJEMAHAN
  //
  // Inggris dan Indonesia langsung tampil.
  //
  // Tidak menggunakan:
  // - _flipped.
  // - Tombol Lihat Jawaban.
  // - Tombol Balik Kartu.
  // - Tombol Balik Kembali.
  //
  // Simbol IPA tidak ditampilkan di sini.
  // Data pronunciation tidak dihapus
  // dari StudyWord atau LearningStore.
  // ==========================================

  Widget _buildLanguageSection(StudyWord word, {required bool indonesian}) {
    final language = indonesian ? 'id-ID' : 'en-US';

    final languageLabel = indonesian ? 'BAHASA INDONESIA' : 'BAHASA INGGRIS';

    final value = indonesian ? word.meaning.trim() : word.word.trim();

    final displayText = value.isEmpty ? 'Belum tersedia' : value;

    final textColor = value.isEmpty
        ? colors.muted
        : indonesian
        ? colors.primary
        : colors.ink;

    return Column(
      children: [
        Text(
          languageLabel,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: colors.muted,
            fontSize: 11,
            letterSpacing: 0.5,
            fontWeight: FontWeight.w700,
          ),
        ),

        const SizedBox(height: 10),

        // ==================================
        // KATA DAN SPEAKER
        //
        // Wrap mencegah overflow untuk
        // frasa yang lebih panjang.
        // ==================================
        Wrap(
          spacing: 7,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              displayText,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textColor,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.7,
                height: 1.2,
              ),
            ),

            _buildSpeakerButton(word, language: language),
          ],
        ),

        // ==================================
        // JENIS KATA
        //
        // Hanya ditampilkan pada bagian
        // Inggris dan jika data tersedia.
        // ==================================
        if (!indonesian && word.wordType.trim().isNotEmpty) ...[
          const SizedBox(height: 8),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: colors.selected,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              word.wordType,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
          ),
        ],
      ],
    );
  }

  // ==========================================
  // FLASHCARD
  //
  // DESAIN:
  // - Lapisan kartu belakang dipertahankan.
  // - Gradient kartu dipertahankan.
  // - Border radius dipertahankan.
  // - Shadow dipertahankan.
  //
  // UX:
  // - Kata Inggris langsung tampil.
  // - Arti Indonesia langsung tampil.
  // - Audio tersedia pada kedua bahasa.
  // - Contoh kalimat langsung ditampilkan.
  // - Tidak ada interaksi untuk membuka arti.
  // ==========================================

  Widget _buildFlashcard(StudyWord word) {
    final hasExample =
        word.exampleEnglish.trim().isNotEmpty ||
        word.exampleIndonesia.trim().isNotEmpty;

    return Stack(
      children: [
        // ==================================
        // LAPISAN KARTU BELAKANG
        // ==================================

        Positioned(
          left: 16,
          right: 16,
          bottom: 4,
          child: Container(
            height: 100,
            decoration: BoxDecoration(
              color: colors.border,
              borderRadius: BorderRadius.circular(30),
            ),
          ),
        ),

        Positioned(
          left: 8,
          right: 8,
          bottom: 14,
          child: Container(
            height: 100,
            decoration: BoxDecoration(
              color: colors.selected,
              borderRadius: BorderRadius.circular(30),
            ),
          ),
        ),

        // ==================================
        // KARTU UTAMA
        // ==================================
        Padding(
          padding: const EdgeInsets.only(bottom: 25),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 340),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [colors.infoBackground, colors.surface],
              ),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: colors.border),
              boxShadow: [
                BoxShadow(
                  color: colors.muted.withValues(alpha: 0.13),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(21),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // ==========================
                  // STATUS KOSAKATA
                  // ==========================

                  _buildWordStatus(word),

                  const SizedBox(height: 22),

                  // ==========================
                  // ANIMASI PERGANTIAN KATA
                  //
                  // Tidak menggunakan
                  // animasi balik kartu.
                  // ==========================
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      return FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(
                            begin: 0.96,
                            end: 1.0,
                          ).animate(animation),
                          child: child,
                        ),
                      );
                    },
                    layoutBuilder: (currentChild, previousChildren) {
                      return currentChild ?? const SizedBox.shrink();
                    },
                    child: Column(
                      key: ValueKey(_wordKey(word)),
                      children: [
                        // ===================
                        // BAHASA INGGRIS
                        // ===================

                        _buildLanguageSection(word, indonesian: false),

                        const SizedBox(height: 18),

                        Divider(
                          color: colors.border,
                          thickness: 1.5,
                          height: 1.5,
                        ),

                        const SizedBox(height: 18),

                        // ===================
                        // BAHASA INDONESIA
                        // ===================
                        _buildLanguageSection(word, indonesian: true),

                        // ===================
                        // CONTOH KALIMAT
                        //
                        // Hanya tampil apabila
                        // tersedia pada data.
                        // ===================
                        if (hasExample) ...[
                          const SizedBox(height: 22),

                          _buildExampleCard(word),
                        ],
                      ],
                    ),
                  ),

                  // ==========================
                  // NAVIGASI FLASHCARD
                  // ==========================
                  if (_filteredWords.length > 1) ...[
                    const SizedBox(height: 20),

                    _buildCardNavigation(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // CONTOH KALIMAT
  //
  // Hanya menggunakan data asli StudyWord.
  //
  // Tidak membuat contoh kalimat dummy.
  // Tidak membuat terjemahan buatan.
  // ==========================================

  Widget _buildExampleCard(StudyWord word) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.selected,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.format_quote_rounded, color: colors.primary, size: 20),

              const SizedBox(width: 7),

              Expanded(
                child: Text(
                  'CONTOH KALIMAT',
                  style: TextStyle(
                    color: colors.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          if (word.exampleEnglish.trim().isNotEmpty)
            Text(
              word.exampleEnglish,
              style: TextStyle(color: colors.ink, fontSize: 14, height: 1.45),
            ),

          if (word.exampleIndonesia.trim().isNotEmpty) ...[
            if (word.exampleEnglish.trim().isNotEmpty)
              const SizedBox(height: 6),

            Text(
              word.exampleIndonesia,
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.45),
            ),
          ],
        ],
      ),
    );
  }

  // ==========================================
  // NAVIGASI KARTU
  //
  // Desain tombol Sebelumnya dan Berikutnya
  // tetap dipertahankan.
  // ==========================================

  Widget _buildCardNavigation() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _interactionLocked ? null : _previousCard,
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
            label: const Text(
              'Sebelumnya',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.primary,
              side: BorderSide(color: colors.border),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
        ),

        const SizedBox(width: 9),

        Expanded(
          child: OutlinedButton(
            onPressed: _interactionLocked ? null : _nextCard,
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.primary,
              side: BorderSide(color: colors.border),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    'Berikutnya',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),

                SizedBox(width: 4),

                Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // TOMBOL REVIEW
  //
  // Tidak lagi membutuhkan _flipped.
  //
  // Pengguna dapat langsung memilih:
  // - Lagi.
  // - Sulit.
  // - Hafal.
  // ==========================================

  Widget _answerButton({
    required String title,
    required String subtitle,
    required Color fill,
    required Color textColor,
    required WordLevel result,
    bool repeatImmediately = false,
  }) {
    final enabled =
        !_interactionLocked &&
        !_loading &&
        !_loadFailed &&
        _currentWord != null &&
        _data?.dailyGoal != null;

    return Expanded(
      child: Semantics(
        button: true,
        enabled: enabled,
        child: Material(
          color: fill,
          borderRadius: BorderRadius.circular(23),
          child: InkWell(
            onTap: enabled
                ? () {
                    unawaited(
                      _reviewWord(result, repeatImmediately: repeatImmediately),
                    );
                  }
                : null,
            borderRadius: BorderRadius.circular(23),
            child: Container(
              constraints: const BoxConstraints(minHeight: 81),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(23),
                border: Border.all(color: textColor.withValues(alpha: 0.23)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),

                  const SizedBox(height: 5),

                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 11,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // REVIEW ACTIONS
  //
  // Tombol penilaian langsung ditampilkan.
  //
  // Tidak ada lagi informasi:
  // "Lihat jawaban terlebih dahulu."
  //
  // Penilaian berdasarkan evaluasi mandiri
  // pengguna, bukan jawaban Smart Quiz.
  // ==========================================

  Widget _buildReviewActions() {
    return Column(
      children: [
        Text(
          'Seberapa kamu ingat kata ini?',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: colors.muted,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),

        const SizedBox(height: 13),

        if (_saving)
          SizedBox(
            height: 81,
            child: Center(
              child: CircularProgressIndicator(
                color: colors.primary,
                strokeWidth: 2.5,
              ),
            ),
          )
        else
          Row(
            children: [
              // ==============================
              // LAGI - ULANGI KARTU
              // ==============================

              _answerButton(
                title: 'Lagi',
                subtitle: 'Ulangi',
                fill: colors.errorBackground,
                textColor: colors.error,
                result: WordLevel.review,
                repeatImmediately: true,
              ),

              const SizedBox(width: 10),

              // ==============================
              // SULIT - PERLU REVIEW
              // ==============================
              _answerButton(
                title: 'Sulit',
                subtitle: 'Perlu review',
                fill: colors.warningBackground,
                textColor: colors.warning,
                result: WordLevel.review,
              ),

              const SizedBox(width: 10),

              // ==============================
              // HAFAL - DIKUASAI
              // ==============================
              _answerButton(
                title: 'Hafal',
                subtitle: 'Dikuasai',
                fill: colors.success,
                textColor: context.isDarkMode
                    ? colors.background
                    : colors.white,
                result: WordLevel.mastered,
              ),
            ],
          ),
      ],
    );
  }

  // ==========================================
  // NAVIGASI BAWAH CADANGAN
  //
  // Desain navigasi asli dipertahankan.
  // Audio dihentikan sebelum pindah tab.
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
      padding: const EdgeInsets.fromLTRB(8, 9, 8, 8),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: List.generate(5, (index) {
          final active = index == 2;

          return Expanded(
            child: InkWell(
              onTap: _interactionLocked
                  ? null
                  : () {
                      unawaited(_navigateToTab(index));
                    },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 51,
                    height: 35,
                    decoration: BoxDecoration(
                      color: active ? colors.selected : colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      icons[index],
                      color: active ? colors.primary : colors.muted,
                      size: 23,
                    ),
                  ),

                  const SizedBox(height: 5),

                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[index],
                      style: TextStyle(
                        color: active ? colors.primary : colors.muted,
                        fontSize: 11,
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

  // ==========================================
  // KONTEN HALAMAN
  // ==========================================

  Widget _buildContent() {
    final currentWord = _currentWord;

    final goal = _data?.dailyGoal;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
      children: [
        // ==================================
        // HEADER
        // ==================================

        _buildHeader(),

        const SizedBox(height: 24),

        // ==================================
        // GAGAL MEMUAT DATA
        // ==================================
        if (_loadFailed || _data == null)
          _buildErrorCard()
        else ...[
          // ================================
          // TARGET HARIAN
          // ================================

          _buildDailyTarget(),

          const SizedBox(height: 23),

          // ================================
          // FILTER
          // ================================
          _buildFilters(),

          const SizedBox(height: 24),

          // ================================
          // KONDISI KOSONG
          // ================================
          if (currentWord == null)
            _buildEmptyCard()
          // ================================
          // TARGET BELUM DIPILIH
          // ================================
          else if (goal == null)
            _buildGoalRequiredCard()
          // ================================
          // FLASHCARD
          //
          // Inggris dan Indonesia langsung
          // ditampilkan dalam satu kartu.
          // ================================
          else ...[
            _buildCardCounter(),

            const SizedBox(height: 14),

            _buildFlashcard(currentWord),

            const SizedBox(height: 22),

            // Tombol penilaian langsung
            // tersedia tanpa membuka arti.
            _buildReviewActions(),
          ],
        ],
      ],
    );
  }

  // ==========================================
  // HALAMAN UTAMA
  //
  // Tombol Back perangkat ditangani agar
  // audio dihentikan sebelum route ditutup.
  //
  // Pengguna tidak dapat keluar saat
  // penyimpanan review berlangsung.
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final embedded = MainTabShell.isEmbedded(context);

    return PopScope<void>(
      canPop: _allowExit,

      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _allowExit || _interactionLocked) {
          return;
        }

        unawaited(_goBack());
      },

      child: Scaffold(
        backgroundColor: colors.background,

        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: _loading
                    ? Center(
                        child: CircularProgressIndicator(
                          color: colors.primary,
                          strokeWidth: 2.5,
                        ),
                      )
                    : _buildContent(),
              ),

              // ==================================
              // PENCEGAHAN NAVIGASI GANDA
              // ==================================
              if (!embedded) _buildBottomNavigation(),
            ],
          ),
        ),
      ),
    );
  }
}
