import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../services/learning_store.dart';
import '../services/settings_store.dart';
import '../theme/theme_extensions.dart';
import '../widgets/bottom_nav.dart';
import '../nav.dart';

// ==========================================
// LASTSEEN - VOCABULARY LIBRARY
// CENTRALIZED LIGHT & DARK THEME
// EMPTY STATE - NO DUMMY DATA
// REVIEW: Inggris dan Indonesia langsung tampil.
// Audio terpisah, target harian, dan pengamanan operasi async.
// ==========================================

class S13Vocabulary extends StatefulWidget {
  const S13Vocabulary({super.key});

  @override
  State<S13Vocabulary> createState() => _S13VocabularyState();
}

class _S13VocabularyState extends State<S13Vocabulary>
    with WidgetsBindingObserver {
  // ==========================================
  // SISTEM TEMA TERPUSAT
  // ==========================================

  AppThemeColors get colors => context.appColors;

  Color get masteredColor => colors.success;
  Color get learningColor => colors.primary;
  Color get reviewColor => colors.warning;

  // ==========================================
  // TYPOGRAPHY
  // ==========================================

  TextStyle get pageTitleStyle => TextStyle(
    color: colors.ink,
    fontSize: 27,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.9,
    height: 1.15,
  );

  TextStyle get pageSubtitleStyle =>
      TextStyle(color: colors.muted, fontSize: 13, height: 1.4);

  TextStyle get sectionTitleStyle =>
      TextStyle(color: colors.ink, fontSize: 16, fontWeight: FontWeight.w800);

  TextStyle get vocabularyTitleStyle => TextStyle(
    color: colors.ink,
    fontSize: 15,
    fontWeight: FontWeight.w800,
    height: 1.25,
  );

  TextStyle get vocabularySubtitleStyle =>
      TextStyle(color: colors.muted, fontSize: 13, height: 1.4);

  TextStyle get buttonTextStyle =>
      TextStyle(color: colors.white, fontSize: 14, fontWeight: FontWeight.w800);

  // ==========================================
  // CONTROLLER
  // ==========================================

  final PageController _pageController = PageController(viewportFraction: 0.91);

  final TextEditingController _searchController = TextEditingController();

  final FlutterTts _flutterTts = FlutterTts();

  // ==========================================
  // STATE
  // ==========================================

  int filterIndex = 0;
  int cardIndex = 0;

  bool _searchOpen = false;
  bool _loading = true;
  bool _speaking = false;
  bool _reviewing = false;

  String _searchQuery = '';

  bool _loadFailed = false;
  bool _tabVisible = false;
  bool _mutating = false;
  bool _modalOpen = false;
  bool _navigationBusy = false;
  bool _appActive = true;
  int _speechGeneration = 0;
  String? _speechText;
  String? _speechLanguage;
  Future<void> _audioQueue = Future<void>.value();

  bool get _pageActive =>
      mounted &&
      _tabVisible &&
      _appActive &&
      ModalRoute.of(context)?.isCurrent != false;

  bool get _busy => _modalOpen || _mutating || _reviewing || _navigationBusy;

  bool _canSpeak(BuildContext? owner) {
    if (!mounted ||
        !_tabVisible ||
        !_appActive ||
        _navigationBusy ||
        _reviewing ||
        _loading ||
        _loadFailed)
      return false;
    if (owner != null) {
      return owner.mounted && ModalRoute.of(owner)?.isCurrent == true;
    }
    return !_modalOpen && _pageActive;
  }

  Future<void> _queueAudio(Future<void> Function() operation) {
    final result = _audioQueue.then<void>((_) => operation());
    _audioQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return result;
  }

  Future<void> _stopSpeaking() async {
    _speechGeneration++;
    if (mounted && _speaking) {
      setState(() {
        _speaking = false;
        _speechText = null;
        _speechLanguage = null;
      });
    }
    try {
      await _queueAudio(() async {
        await _flutterTts.stop();
      });
    } catch (error) {
      debugPrint('Gagal menghentikan audio: $error');
    }
  }

  // Modal dikunci sebelum await, termasuk ketika audio dihentikan.
  Future<T?> _withModal<T>(Future<T?> Function() open) async {
    if (_busy || !_pageActive || _loading || _loadFailed) return null;
    setState(() {
      _modalOpen = true;
    });
    try {
      await _stopSpeaking();
      if (!mounted || !_pageActive) return null;
      return await open();
    } catch (error) {
      debugPrint('Gagal membuka dialog Library: $error');
      _showMessage('Dialog belum dapat dibuka.');
      return null;
    } finally {
      await _stopSpeaking();
      if (mounted)
        setState(() {
          _modalOpen = false;
        });
    }
  }

  int _loadGeneration = 0;

  int get _practiceCount => _reviewWords + _learningWords;

  // ==========================================
  // VOCABULARY DATA
  // LearningStore adalah sumber data utama.
  // Tidak menggunakan kosakata dummy.
  // ==========================================

  final List<VocabCard> _vocab = [];

  // ==========================================
  // STATISTIK KOSAKATA
  // ==========================================

  int get _totalWords => _vocab.length;

  int get _masteredWords =>
      _vocab.where((word) => word.status == VocabStatus.mastered).length;

  int get _learningWords =>
      _vocab.where((word) => word.status == VocabStatus.learning).length;

  int get _reviewWords =>
      _vocab.where((word) => word.status == VocabStatus.review).length;

  int get _masteredPercent {
    if (_totalWords == 0) return 0;

    return ((_masteredWords / _totalWords) * 100).round();
  }

  int get _estimatedReviewMinutes {
    return math.max(1, (_practiceCount * 15 / 60).ceil());
  }

  // ==========================================
  // FILTER + SEARCH
  // ==========================================

  List<VocabCard> get _filteredVocab {
    final query = _searchQuery.trim().toLowerCase();

    return _vocab.where((word) {
      bool matchesFilter = true;

      if (filterIndex == 1) {
        matchesFilter = word.status == VocabStatus.review;
      } else if (filterIndex == 2) {
        matchesFilter = word.status == VocabStatus.mastered;
      }

      final matchesSearch =
          query.isEmpty ||
          word.english.toLowerCase().contains(query) ||
          word.indonesia.toLowerCase().contains(query) ||
          word.example.toLowerCase().contains(query) ||
          word.exampleIndonesia.toLowerCase().contains(query) ||
          word.wordType.toLowerCase().contains(query);

      return matchesFilter && matchesSearch;
    }).toList();
  }

  // ==========================================
  // LIFECYCLE
  // ==========================================

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appActive = lifecycle == null || lifecycle == AppLifecycleState.resumed;

    LearningStore.changes.addListener(_onWordsChanged);

    _loadVocabulary();
  }

  void _onWordsChanged() {
    if (mounted) _loadVocabulary();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final visible = TickerMode.valuesOf(context).enabled;

    if (visible == _tabVisible) return;

    _tabVisible = visible;

    if (visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _tabVisible) {
          _loadVocabulary(autoPlay: true);
        }
      });
    } else {
      unawaited(_stopSpeaking());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    if (_appActive) {
      unawaited(_loadVocabulary());
    } else {
      unawaited(_stopSpeaking());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    LearningStore.changes.removeListener(_onWordsChanged);

    _pageController.dispose();
    _searchController.dispose();
    _loadGeneration++;
    _speechGeneration++;
    unawaited(
      _queueAudio(() async {
        try {
          await _flutterTts.stop();
        } catch (_) {}
      }),
    );

    super.dispose();
  }

  // ==========================================
  // MEMUAT KOSAKATA
  // ==========================================

  Future<void> _loadVocabulary({bool autoPlay = false}) async {
    final generation = ++_loadGeneration;

    try {
      final words = await LearningStore.getWords();

      if (!mounted || generation != _loadGeneration) {
        return;
      }

      final previous = _vocab.isNotEmpty && cardIndex < _vocab.length
          ? _vocab[cardIndex]
          : null;
      final oldId = _vocab.isNotEmpty && cardIndex < _vocab.length
          ? _vocab[cardIndex].id
          : null;

      final restored = words.map(VocabCard.fromStudyWord).toList();

      final nextIndex = restored.indexWhere((word) => word.id == oldId);

      setState(() {
        _vocab
          ..clear()
          ..addAll(restored);

        cardIndex = nextIndex >= 0 ? nextIndex : 0;

        _loading = false;
        _loadFailed = false;
      });

      final current = _vocab.isEmpty ? null : _vocab[cardIndex];
      if (previous?.id != current?.id ||
          previous?.english != current?.english ||
          previous?.indonesia != current?.indonesia) {
        unawaited(_stopSpeaking());
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || generation != _loadGeneration) {
          return;
        }

        if (_vocab.isNotEmpty && _pageController.hasClients) {
          final page = _pageController.page;

          if (page != null && page.round() != cardIndex) {
            _pageController.jumpToPage(cardIndex);
          }
        }

        if (autoPlay) _autoSpeakCurrent();
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) {
        return;
      }

      setState(() {
        _loading = false;
        _loadFailed = true;
      });

      unawaited(_stopSpeaking());
      if (_pageActive) _showMessage('Data kosakata belum berhasil dimuat.');
    }
  }

  // ==========================================
  // AUTO PLAY AUDIO
  // ==========================================

  void _autoSpeakCurrent() {
    if (!_canSpeak(null) ||
        _busy ||
        _vocab.isEmpty ||
        cardIndex >= _vocab.length ||
        !SettingsStore.notifier.value.autoPlayAudio)
      return;
    final word = _vocab[cardIndex];
    unawaited(_speak(word.english, automatic: true));
  }

  // ==========================================
  // SNACKBAR
  // ==========================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ==========================================
  // FORMAT DISPLAY WORD
  // ==========================================

  String _displayWord(String value) {
    final text = value.trim();

    if (text.isEmpty) return '';

    if (text == text.toUpperCase()) {
      final lower = text.toLowerCase();

      return lower[0].toUpperCase() + lower.substring(1);
    }

    return text;
  }

  // ==========================================
  // TEXT TO SPEECH
  // ==========================================

  Future<void> _speak(
    String text, {
    String language = 'en-US',
    BuildContext? owner,
    bool automatic = false,
  }) async {
    text = text.trim();
    if (!_canSpeak(owner) || text.isEmpty) return;
    if (_speaking && _speechText == text && _speechLanguage == language) {
      if (!automatic) await _stopSpeaking();
      return;
    }
    final generation = ++_speechGeneration;
    setState(() {
      _speaking = true;
      _speechText = text;
      _speechLanguage = language;
    });
    bool current() =>
        generation == _speechGeneration &&
        _canSpeak(owner) &&
        (!automatic || SettingsStore.notifier.value.autoPlayAudio);
    bool started = false;
    void finish() {
      if (mounted && generation == _speechGeneration) {
        setState(() {
          _speaking = false;
          _speechText = null;
          _speechLanguage = null;
        });
      }
    }

    Future<void> waitPlayback(Future<dynamic> playback) async {
      try {
        final result = await playback;
        if (result == 0 && current())
          _showMessage('Pelafalan tidak dapat diputar.');
      } catch (_) {
        if (current()) _showMessage('Pelafalan tidak dapat diputar.');
      } finally {
        finish();
      }
    }

    try {
      await _queueAudio(() async {
        if (!current()) return;
        await _flutterTts.stop();
        if (!current()) return;
        final available = await _flutterTts.isLanguageAvailable(language);
        if (!current()) return;
        if (available != true) {
          _showMessage('Bahasa pelafalan belum tersedia di perangkat.');
          return;
        }
        await _flutterTts.setLanguage(language);
        if (!current()) return;
        await _flutterTts.setSpeechRate(
          SettingsStore.notifier.value.ttsSpeechRate,
        );
        if (!current()) return;
        await _flutterTts.setPitch(1.0);
        if (!current()) return;
        await _flutterTts.setVolume(1.0);
        if (!current()) return;
        await _flutterTts.awaitSpeakCompletion(true);
        if (!current()) return;
        final playback = _flutterTts.speak(text);
        started = true;
        unawaited(waitPlayback(playback));
      });
    } catch (_) {
      if (current()) _showMessage('Pelafalan tidak dapat diputar.');
    } finally {
      if (!started) finish();
    }
  }

  // ==========================================
  // SEARCH CONTROL
  // ==========================================

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;

      if (!_searchOpen) {
        _searchController.clear();
        _searchQuery = '';
      }
    });

    if (!_searchOpen) {
      FocusScope.of(context).unfocus();
    }
  }

  // ==========================================
  // STATUS DESIGN
  // ==========================================

  Color _statusColor(VocabStatus status) {
    switch (status) {
      case VocabStatus.mastered:
        return colors.success;

      case VocabStatus.learning:
        return colors.primary;

      case VocabStatus.review:
        return colors.warning;
    }
  }

  Color _statusBackground(VocabStatus status) {
    switch (status) {
      case VocabStatus.mastered:
        return colors.successBackground;

      case VocabStatus.learning:
        return colors.selected;

      case VocabStatus.review:
        return colors.warningBackground;
    }
  }

  Color _avatarBackground(VocabStatus status) {
    return _statusBackground(status);
  }

  String _statusLabel(VocabStatus status) {
    switch (status) {
      case VocabStatus.mastered:
        return 'Hafal';

      case VocabStatus.learning:
        return 'Belajar';

      case VocabStatus.review:
        return 'Review';
    }
  }

  // ==========================================
  // HEADER ACTION BUTTON
  // ==========================================

  Widget _buildHeaderButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
    bool filled = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: filled ? colors.brandPrimary : colors.surface,
          borderRadius: BorderRadius.circular(17),
          border: filled ? null : Border.all(color: colors.border, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: filled
                  ? colors.brandPrimary.withValues(alpha: 0.20)
                  : colors.ink.withValues(alpha: 0.035),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Material(
          color: colors.transparent,
          borderRadius: BorderRadius.circular(17),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(17),
            child: Icon(
              icon,
              color: filled ? colors.white : colors.ink,
              size: filled ? 28 : 23,
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // HEADER LIBRARY
  // ==========================================

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Library', maxLines: 2, style: pageTitleStyle),
              const SizedBox(height: 4),
              Text('$_totalWords kata tersimpan', style: pageSubtitleStyle),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _buildHeaderButton(
          icon: _searchOpen ? Icons.close_rounded : Icons.search_rounded,
          tooltip: _searchOpen ? 'Tutup pencarian' : 'Cari kosakata',
          onTap: _loading || _busy ? null : _toggleSearch,
        ),
        const SizedBox(width: 10),
        _buildHeaderButton(
          icon: Icons.add_rounded,
          tooltip: 'Tambah kosakata',
          filled: true,
          onTap: _loading || _busy ? null : () => _openWordEditor(),
        ),
      ],
    );
  }

  // ==========================================
  // SEARCH FIELD
  // ==========================================

  Widget _buildSearchField() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: !_searchOpen
          ? const SizedBox.shrink(key: ValueKey('searchClosed'))
          : Padding(
              key: const ValueKey('searchOpen'),
              padding: const EdgeInsets.only(top: 16),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value;
                  });
                },
                style: TextStyle(color: colors.ink, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Cari kata atau terjemahan...',
                  hintStyle: TextStyle(color: colors.muted, fontSize: 13),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: colors.muted,
                    size: 22,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Hapus pencarian',
                          onPressed: () {
                            _searchController.clear();

                            setState(() {
                              _searchQuery = '';
                            });
                          },
                          icon: Icon(
                            Icons.close_rounded,
                            color: colors.muted,
                            size: 19,
                          ),
                        )
                      : null,
                  filled: true,
                  fillColor: colors.surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 15,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(color: colors.border, width: 1.2),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(color: colors.primary, width: 1.4),
                  ),
                ),
              ),
            ),
    );
  }

  // ==========================================
  // FLASHCARD CAROUSEL
  // ==========================================

  Widget _buildFlashcardCarousel() {
    if (_vocab.isEmpty) {
      return _buildEmptyFlashcard();
    }

    return Column(
      children: [
        SizedBox(
          height: 224,
          child: PageView.builder(
            controller: _pageController,
            itemCount: _vocab.length,
            padEnds: false,
            physics: const BouncingScrollPhysics(),
            onPageChanged: (index) {
              if (index < 0 || index >= _vocab.length) return;
              unawaited(_stopSpeaking());
              setState(() {
                cardIndex = index;
              });
              _autoSpeakCurrent();
            },
            itemBuilder: (context, index) {
              final word = _vocab[index];
              final active = cardIndex == index;

              return Padding(
                padding: const EdgeInsets.fromLTRB(3, 4, 11, 14),
                child: AnimatedScale(
                  scale: active ? 1.0 : 0.95,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  child: _buildFlashcard(word, index),
                ),
              );
            },
          ),
        ),
        _buildCarouselIndicator(),
      ],
    );
  }

  // ==========================================
  // FLASHCARD
  // Gradient asli dipertahankan.
  // ==========================================

  Widget _buildFlashcard(VocabCard word, int index) {
    final gradient = index.isEven
        ? colors.primaryGradient
        : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.primaryGradient.colors[1],
              colors.brandSecondary,
              const Color(0xFF8958F6),
            ],
          );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: colors.brandPrimary.withValues(alpha: 0.22),
            blurRadius: 25,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Material(
        color: colors.transparent,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: gradient,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            // Kartu aktif sudah menampilkan kedua bahasa.
            onTap: _busy || cardIndex == index
                ? null
                : () {
                    if (_pageController.hasClients) {
                      _pageController.animateToPage(
                        index,
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                      );
                    }
                  },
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
                        color: colors.white.withValues(alpha: 0.10),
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
                        color: colors.white.withValues(alpha: 0.06),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(21, 15, 17, 17),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.auto_awesome_rounded,
                                    color: colors.white,
                                    size: 15,
                                  ),
                                  const SizedBox(width: 7),
                                  Flexible(
                                    child: Text(
                                      index == 0 ? 'Kata pilihan' : 'Flashcard',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: colors.white.withValues(
                                          alpha: 0.88,
                                        ),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const Spacer(),
                          _buildSpeakButton(
                            text: word.english,
                            language: 'en-US',
                            enabled: cardIndex == index,
                          ),
                        ],
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: TweenAnimationBuilder<double>(
                                key: ValueKey('${word.id}-${word.english}'),
                                tween: Tween<double>(begin: 0, end: 1),
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                                builder: (context, value, child) {
                                  return Opacity(
                                    opacity: value,
                                    child: Transform.translate(
                                      offset: Offset(0, 8 * (1 - value)),
                                      child: child,
                                    ),
                                  );
                                },
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: constraints.maxWidth,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _displayWord(word.english),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: colors.white,
                                            fontSize: 29,
                                            height: 1.12,
                                            letterSpacing: -0.7,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 7),
                                        Text(
                                          word.example.isNotEmpty
                                              ? word.example
                                              : 'English vocabulary',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: colors.white.withValues(
                                              alpha: 0.90,
                                            ),
                                            fontSize: 12,
                                            height: 1.4,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Text(
                              word.indonesia,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.white,
                                fontSize: 19,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildSpeakButton(
                            text: word.indonesia,
                            language: 'id-ID',
                            enabled: cardIndex == index,
                          ),
                        ],
                      ),
                    ],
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
  // SPEAK BUTTON
  // ==========================================

  Widget _buildSpeakButton({
    required String text,
    required String language,
    required bool enabled,
  }) {
    final active =
        enabled &&
        _speaking &&
        _speechText == text.trim() &&
        _speechLanguage == language;
    return Tooltip(
      message: active
          ? 'Hentikan pelafalan'
          : (language == 'id-ID'
                ? 'Dengarkan Bahasa Indonesia'
                : 'Dengarkan Bahasa Inggris'),
      child: Material(
        color: colors.white.withValues(alpha: 0.13),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: !enabled || _busy || text.trim().isEmpty
              ? null
              : () {
                  unawaited(_speak(text, language: language));
                },
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Icon(
                active ? Icons.stop_rounded : Icons.volume_up_rounded,
                color: colors.white,
                size: 23,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // CAROUSEL INDICATOR
  // ==========================================

  Widget _buildCarouselIndicator() {
    const maxIndicators = 7;

    final total = _vocab.length;

    final visibleCount = math.min(total, maxIndicators);

    final start = math.max(0, math.min(cardIndex - 3, total - visibleCount));

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Kartu sebelumnya',
          visualDensity: VisualDensity.compact,
          onPressed: cardIndex > 0
              ? () {
                  if (!_pageController.hasClients) return;

                  _pageController.previousPage(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                  );
                }
              : null,
          icon: const Icon(Icons.chevron_left_rounded, size: 20),
        ),
        ...List.generate(visibleCount, (position) {
          final index = start + position;
          final active = cardIndex == index;

          return AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: active ? 20 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: active ? colors.secondary : colors.infoBackground,
              borderRadius: BorderRadius.circular(10),
            ),
          );
        }),
        IconButton(
          tooltip: 'Kartu berikutnya',
          visualDensity: VisualDensity.compact,
          onPressed: cardIndex < total - 1
              ? () {
                  if (!_pageController.hasClients) return;

                  _pageController.nextPage(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                  );
                }
              : null,
          icon: const Icon(Icons.chevron_right_rounded, size: 20),
        ),
      ],
    );
  }

  // ==========================================
  // EMPTY FLASHCARD
  // ==========================================

  Widget _buildEmptyFlashcard() {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: colors.primaryGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: colors.brandPrimary.withValues(alpha: 0.22),
            blurRadius: 25,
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
                  color: colors.white.withValues(alpha: 0.10),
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
                  color: colors.white.withValues(alpha: 0.06),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 23, 22, 23),
            child: Column(
              children: [
                Container(
                  width: 53,
                  height: 53,
                  decoration: BoxDecoration(
                    color: colors.white.withValues(alpha: 0.17),
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: Icon(
                    Icons.style_outlined,
                    color: colors.white,
                    size: 30,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Mulai koleksi kosakatamu',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tambahkan kosakata yang ingin '
                  'kamu pelajari.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.white.withValues(alpha: 0.90),
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                Material(
                  color: colors.white,
                  borderRadius: BorderRadius.circular(30),
                  child: InkWell(
                    onTap: () => _openWordEditor(),
                    borderRadius: BorderRadius.circular(30),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 19,
                        vertical: 12,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            color: colors.brandPrimary,
                            size: 21,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            'Tambah kosakata',
                            style: TextStyle(
                              color: colors.brandPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // VOCABULARY PROGRESS
  // ==========================================

  Widget _buildProgressCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: colors.border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: colors.ink.withValues(alpha: 0.035),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Progres kosakata', style: sectionTitleStyle),
              ),
              const SizedBox(width: 8),
              Text(
                '$_masteredPercent% dikuasai',
                style: TextStyle(
                  color: _totalWords == 0 ? colors.muted : colors.success,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildProgressBar(),
          const SizedBox(height: 12),
          Wrap(
            spacing: 15,
            runSpacing: 8,
            children: [
              _buildProgressLegend(
                color: masteredColor,
                label: 'Dikuasai',
                count: _masteredWords,
              ),
              _buildProgressLegend(
                color: learningColor,
                label: 'Belajar',
                count: _learningWords,
              ),
              _buildProgressLegend(
                color: reviewColor,
                label: 'Review',
                count: _reviewWords,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // SEGMENTED PROGRESS BAR
  // ==========================================

  Widget _buildProgressBar() {
    if (_totalWords == 0) {
      return Container(
        height: 12,
        decoration: BoxDecoration(
          color: colors.border,
          borderRadius: BorderRadius.circular(20),
        ),
      );
    }

    return Row(
      children: [
        if (_masteredWords > 0)
          Expanded(
            flex: _masteredWords,
            child: _progressSegment(masteredColor),
          ),
        if (_masteredWords > 0 && (_learningWords > 0 || _reviewWords > 0))
          const SizedBox(width: 4),
        if (_learningWords > 0)
          Expanded(
            flex: _learningWords,
            child: _progressSegment(learningColor),
          ),
        if (_learningWords > 0 && _reviewWords > 0) const SizedBox(width: 4),
        if (_reviewWords > 0)
          Expanded(flex: _reviewWords, child: _progressSegment(reviewColor)),
      ],
    );
  }

  Widget _progressSegment(Color color) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      height: 12,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
    );
  }

  Widget _buildProgressLegend({
    required Color color,
    required String label,
    required int count,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label $count',
          style: TextStyle(
            color: colors.muted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  // ==========================================
  // FILTER CHIPS
  // ==========================================

  Widget _buildFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _buildFilterChip('Semua', 0, _totalWords),
          const SizedBox(width: 8),
          _buildFilterChip('Perlu Review', 1, _reviewWords),
          const SizedBox(width: 8),
          _buildFilterChip('Dikuasai', 2, _masteredWords),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, int index, int count) {
    final active = filterIndex == index;

    return Semantics(
      button: true,
      selected: active,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: active ? colors.brandPrimary : colors.surface,
          borderRadius: BorderRadius.circular(25),
          border: Border.all(
            color: active ? colors.brandPrimary : colors.border,
            width: 1.2,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: colors.brandPrimary.withValues(alpha: 0.18),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ]
              : [],
        ),
        child: Material(
          color: colors.transparent,
          borderRadius: BorderRadius.circular(25),
          child: InkWell(
            borderRadius: BorderRadius.circular(25),
            onTap: () {
              setState(() {
                filterIndex = index;
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? colors.white.withValues(alpha: 0.20)
                          : colors.background,
                      borderRadius: BorderRadius.circular(15),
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
      ),
    );
  }

  // ==========================================
  // VOCABULARY LIST
  // ==========================================

  Widget _buildVocabularyList() {
    final words = _filteredVocab;

    if (words.isEmpty) {
      return _buildEmptyList();
    }

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: colors.ink.withValues(alpha: 0.035),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          color: colors.surface,
          child: Column(
            children: [
              for (int i = 0; i < words.length; i++) ...[
                _buildVocabularyTile(words[i]),
                if (i < words.length - 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 17),
                    child: Divider(
                      height: 1,
                      thickness: 1,
                      color: colors.border,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // VOCABULARY TILE
  // ==========================================

  Widget _buildVocabularyTile(VocabCard word) {
    final title = _displayWord(word.english);

    final initial = title.isEmpty
        ? '?'
        : String.fromCharCode(title.runes.first).toUpperCase();

    return InkWell(
      onTap: () => _openWordDetails(word),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
        child: Row(
          children: [
            Container(
              width: 49,
              height: 49,
              decoration: BoxDecoration(
                color: _avatarBackground(word.status),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Center(
                child: Text(
                  initial,
                  style: TextStyle(
                    color: _statusColor(word.status),
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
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
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: vocabularyTitleStyle,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    word.indonesia,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: vocabularySubtitleStyle,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 9),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: _statusBackground(word.status),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _statusLabel(word.status),
                style: TextStyle(
                  color: _statusColor(word.status),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // EMPTY STATE
  // ==========================================

  Widget _buildEmptyList() {
    final searching = _searchQuery.trim().isNotEmpty;

    final completelyEmpty = _vocab.isEmpty;

    final title = searching
        ? 'Kosakata tidak ditemukan'
        : completelyEmpty
        ? 'Belum ada kosakata'
        : filterIndex == 1
        ? 'Tidak ada kata yang perlu review'
        : filterIndex == 2
        ? 'Belum ada kata yang dikuasai'
        : 'Koleksi kosakata masih kosong';

    final description = searching
        ? 'Coba gunakan kata kunci yang berbeda.'
        : completelyEmpty
        ? 'Kosakata yang kamu tambahkan '
              'akan muncul di sini.'
        : filterIndex == 1
        ? 'Kamu bisa melanjutkan belajar '
              'kosakata lainnya.'
        : filterIndex == 2
        ? 'Lakukan latihan untuk meningkatkan '
              'penguasaan kosakata.'
        : 'Tambahkan kosakata untuk '
              'memulai belajar.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 23, vertical: 30),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.border, width: 1.2),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: colors.selected,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(
              searching ? Icons.search_off_rounded : Icons.menu_book_rounded,
              color: colors.primary,
              size: 30,
            ),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: vocabularyTitleStyle),
          const SizedBox(height: 7),
          Text(
            description,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted, fontSize: 12, height: 1.45),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // MODAL HANDLE
  // ==========================================

  Widget _buildSheetHandle() {
    return Container(
      width: 38,
      height: 4,
      decoration: BoxDecoration(
        color: colors.border,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }

  // ==========================================
  // WORD DETAILS
  // ==========================================

  Future<void> _openWordDetails(VocabCard word) async {
    final action = await _withModal<String>(
      () => showModalBottomSheet<String>(
        context: context,
        backgroundColor: colors.surface,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        builder: (sheetContext) {
          return SafeArea(
            top: false,
            child: StatefulBuilder(
              builder: (context, setSheetState) {
                final sheetColors = context.appColors;

                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(23, 12, 23, 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Center(child: _buildSheetHandle()),
                      const SizedBox(height: 23),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _displayWord(word.english),
                              style: pageTitleStyle,
                            ),
                          ),
                          _buildHeaderButton(
                            icon: Icons.volume_up_rounded,
                            tooltip: 'Dengarkan pelafalan',
                            onTap: () {
                              unawaited(
                                _speak(word.english, owner: sheetContext),
                              );
                            },
                            filled: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              word.indonesia,
                              style: TextStyle(
                                color: sheetColors.muted,
                                fontSize: 18,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Dengarkan Bahasa Indonesia',
                            onPressed: () => unawaited(
                              _speak(
                                word.indonesia,
                                language: 'id-ID',
                                owner: sheetContext,
                              ),
                            ),
                            icon: Icon(
                              Icons.volume_up_rounded,
                              color: sheetColors.primary,
                            ),
                          ),
                        ],
                      ),
                      if (word.wordType.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          word.wordType,
                          style: TextStyle(
                            color: sheetColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (word.example.trim().isNotEmpty ||
                          word.exampleIndonesia.trim().isNotEmpty) ...[
                        const SizedBox(height: 22),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(17),
                          decoration: BoxDecoration(
                            color: sheetColors.selected,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'CONTOH KALIMAT',
                                style: TextStyle(
                                  color: sheetColors.primary,
                                  fontSize: 12,
                                  letterSpacing: 0.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 9),
                              if (word.example.trim().isNotEmpty)
                                Text(
                                  word.example,
                                  style: TextStyle(
                                    color: sheetColors.ink,
                                    fontSize: 14,
                                    height: 1.45,
                                  ),
                                ),
                              if (word.exampleIndonesia.trim().isNotEmpty) ...[
                                if (word.example.trim().isNotEmpty)
                                  const SizedBox(height: 6),
                                Text(
                                  word.exampleIndonesia,
                                  style: TextStyle(
                                    color: sheetColors.muted,
                                    fontSize: 13,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Text('Status penguasaan', style: sectionTitleStyle),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: VocabStatus.values.map((status) {
                          final selected = word.status == status;

                          return ChoiceChip(
                            selected: selected,
                            showCheckmark: false,
                            label: Text(_statusLabel(status)),
                            selectedColor: _statusBackground(status),
                            backgroundColor: sheetColors.background,
                            labelStyle: TextStyle(
                              color: selected
                                  ? _statusColor(status)
                                  : sheetColors.muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            side: BorderSide(
                              color: selected
                                  ? _statusColor(status).withValues(alpha: 0.4)
                                  : sheetColors.border,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                            onSelected: (_) async {
                              if (_mutating) return;

                              setState(() {
                                _mutating = true;
                              });

                              try {
                                final saved =
                                    await LearningStore.updateWordLevel(
                                      wordId: word.id,
                                      level: _wordLevel(status),
                                    );

                                if (!saved) {
                                  throw StateError('Kosakata tidak ditemukan.');
                                }

                                word.status = status;

                                if (sheetContext.mounted) {
                                  setSheetState(() {});
                                }

                                await _loadVocabulary();
                              } catch (_) {
                                _showMessage('Status kosakata gagal disimpan.');
                              } finally {
                                if (mounted)
                                  setState(() {
                                    _mutating = false;
                                  });
                              }
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                if (!_mutating)
                                  Navigator.pop(sheetContext, 'edit');
                              },
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Edit kata'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: sheetColors.primary,
                                side: BorderSide(color: sheetColors.border),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 15,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                if (!_mutating)
                                  Navigator.pop(sheetContext, 'delete');
                              },
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 19,
                              ),
                              label: const Text('Hapus'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: sheetColors.error,
                                side: BorderSide(
                                  color: sheetColors.error.withValues(
                                    alpha: 0.25,
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 15,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );

    if (!mounted) return;

    if (action == 'edit') {
      await _openWordEditor(existing: word);
    } else if (action == 'delete') {
      await _confirmDelete(word);
    }
  }

  // ==========================================
  // ADD / EDIT WORD
  // ==========================================

  Future<void> _openWordEditor({VocabCard? existing}) async {
    final result = await _withModal<VocabCard>(
      () => showModalBottomSheet<VocabCard>(
        context: context,
        isScrollControlled: true,
        backgroundColor: colors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        builder: (sheetContext) {
          return _VocabularyEditorSheet(
            existing: existing,
            vocabulary: List.unmodifiable(_vocab),
          );
        },
      ),
    );

    if (!mounted || result == null) return;

    if (_mutating || _loadFailed) return;

    setState(() {
      _mutating = true;
    });

    try {
      if (existing == null) {
        await LearningStore.addWord(
          word: result.english,
          meaning: result.indonesia,
          exampleEnglish: result.example,
        );
      } else {
        await LearningStore.updateWord(
          wordId: existing.id,
          word: result.english,
          meaning: result.indonesia,
          exampleEnglish: result.example,
        );
      }

      if (!mounted) return;

      setState(() {
        filterIndex = 0;
      });

      await _loadVocabulary();

      _showMessage(
        existing == null
            ? 'Kosakata baru ditambahkan.'
            : 'Kosakata berhasil diperbarui.',
      );
    } catch (_) {
      _showMessage('Kosakata gagal disimpan. Periksa apakah sudah ada.');
    } finally {
      if (mounted)
        setState(() {
          _mutating = false;
        });
    }
  }

  // ==========================================
  // DELETE WORD
  // ==========================================

  Future<void> _confirmDelete(VocabCard word) async {
    final confirmed = await _withModal<bool>(
      () => showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final dialogColors = dialogContext.appColors;

          return AlertDialog(
            backgroundColor: dialogColors.surface,
            surfaceTintColor: dialogColors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Text(
              'Hapus kosakata?',
              style: TextStyle(
                color: dialogColors.ink,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            content: Text(
              '"${_displayWord(word.english)}" '
              'akan dihapus dari koleksi kosakatamu.',
              style: TextStyle(
                color: dialogColors.muted,
                fontSize: 13,
                height: 1.45,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext, false);
                },
                child: const Text('Batal'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext, true);
                },
                child: Text(
                  'Hapus',
                  style: TextStyle(
                    color: dialogColors.error,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (!mounted || confirmed != true) {
      return;
    }

    if (_mutating || _loadFailed) return;

    setState(() {
      _mutating = true;
    });

    try {
      if (!await LearningStore.deleteWord(word.id)) {
        throw StateError('Kosakata tidak ditemukan.');
      }

      await _loadVocabulary();

      _showMessage('Kosakata telah dihapus.');
    } catch (_) {
      _showMessage('Kosakata gagal dihapus.');
    } finally {
      if (mounted)
        setState(() {
          _mutating = false;
        });
    }
  }

  // ==========================================
  // FLOATING REVIEW BUTTON
  // ==========================================

  Widget _buildReviewButton() {
    final enabled = !_loading && !_loadFailed && !_busy && _practiceCount > 0;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: enabled
            ? LinearGradient(
                colors: [colors.brandPrimary, colors.brandSecondary],
              )
            : null,
        color: enabled ? null : colors.border,
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: colors.brandPrimary.withValues(alpha: 0.25),
                  blurRadius: 20,
                  offset: const Offset(0, 9),
                ),
              ]
            : [],
      ),
      child: Material(
        color: colors.transparent,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          onTap: enabled ? _startReview : null,
          borderRadius: BorderRadius.circular(30),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: enabled
                      ? colors.white.withValues(alpha: 0.23)
                      : colors.background,
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: enabled ? colors.white : colors.muted,
                    size: 25,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    _practiceCount > 0
                        ? 'Mulai Review · $_practiceCount kata'
                        : 'Mulai Review',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: enabled ? TextAlign.start : TextAlign.center,
                    style: buttonTextStyle.copyWith(
                      color: enabled ? colors.white : colors.muted,
                    ),
                  ),
                ),
                if (_practiceCount > 0) ...[
                  const SizedBox(width: 7),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: enabled
                          ? colors.white.withValues(alpha: 0.21)
                          : colors.background,
                      borderRadius: BorderRadius.circular(21),
                    ),
                    child: Text(
                      '± $_estimatedReviewMinutes mnt',
                      style: TextStyle(
                        color: enabled ? colors.white : colors.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ] else
                  const SizedBox(width: 45),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // START REVIEW
  // ==========================================

  Future<void> _startReview() async {
    if (_busy ||
        !_pageActive ||
        _loading ||
        _loadFailed ||
        _practiceCount == 0) {
      return;
    }

    setState(() {
      _reviewing = true;
    });

    try {
      await _stopSpeaking();
      if (!mounted || !_pageActive) return;
      if (await LearningStore.getDailyGoal() == null) {
        if (!mounted || !_pageActive) return;
        final goal = await showDailyGoalPicker(context);
        if (!mounted || goal == null) return;
        await LearningStore.chooseGoalOnce(goal);
      }
      final currentGoal = await LearningStore.getDailyGoal();
      if (!mounted || !_pageActive || currentGoal == null) return;

      // Ambil koleksi terbaru setelah dialog target ditutup.
      final latest = (await LearningStore.getWords())
          .map(VocabCard.fromStudyWord)
          .toList();
      if (!mounted || !_pageActive) return;
      final reviewCards = List<VocabCard>.unmodifiable([
        ...latest.where((word) => word.status == VocabStatus.review),
        ...latest.where((word) => word.status == VocabStatus.learning),
      ]);
      if (reviewCards.isEmpty) return;

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) {
            return _VocabularyReviewSession(
              cards: reviewCards,
              onRated: (word, status) async {
                if (await LearningStore.getWordById(word.id) == null) {
                  throw StateError('Kosakata tidak ditemukan.');
                }

                await LearningStore.reviewWord(
                  wordId: word.id,
                  level: _wordLevel(status),
                );
              },
            );
          },
        ),
      );
    } catch (error) {
      debugPrint('Gagal membuka review: $error');
      _showMessage('Review kosakata belum dapat dibuka.');
    } finally {
      if (mounted) {
        await _loadVocabulary();
      }

      if (mounted) {
        setState(() {
          _reviewing = false;
        });
      }
    }
  }

  // ==========================================
  // MAIN SCREEN
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final embedded = MainTabShell.isEmbedded(context);

    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;

    return PopScope<void>(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: colors.background,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: _loading
                    ? Center(
                        child: CircularProgressIndicator(color: colors.primary),
                      )
                    : _loadFailed
                    ? Center(
                        child: TextButton.icon(
                          onPressed: () => _loadVocabulary(),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Gagal memuat. Coba lagi'),
                        ),
                      )
                    : Stack(
                        children: [
                          // Background lembut.
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color.lerp(
                                      colors.background,
                                      colors.selected,
                                      0.65,
                                    )!,
                                    colors.background,
                                    colors.background,
                                  ],
                                  stops: const [0.0, 0.42, 1.0],
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                ),
                              ),
                            ),
                          ),

                          // Content.
                          Positioned.fill(
                            child: ListView(
                              physics: const BouncingScrollPhysics(),
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: EdgeInsets.fromLTRB(
                                20,
                                18,
                                20,
                                keyboardVisible ? 25 : 110,
                              ),
                              children: [
                                _buildHeader(),
                                _buildSearchField(),
                                const SizedBox(height: 22),
                                _buildFlashcardCarousel(),
                                const SizedBox(height: 18),
                                _buildProgressCard(),
                                const SizedBox(height: 18),
                                _buildFilters(),
                                const SizedBox(height: 17),
                                _buildVocabularyList(),
                              ],
                            ),
                          ),

                          // Bottom fade.
                          if (!keyboardVisible)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: IgnorePointer(
                                child: Container(
                                  height: 108,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        colors.background.withValues(alpha: 0),
                                        colors.background,
                                        colors.background,
                                      ],
                                      stops: const [0.0, 0.65, 1.0],
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                    ),
                                  ),
                                ),
                              ),
                            ),

                          // Floating review.
                          if (!keyboardVisible)
                            Positioned(
                              left: 20,
                              right: 20,
                              bottom: 18,
                              child: _buildReviewButton(),
                            ),
                        ],
                      ),
              ),

              // Bottom navigation LastSeen.
              if (!embedded)
                BottomNav(
                  currentIndex: 3,
                  onChanged: (index) {
                    if (_busy || !_pageActive) return;
                    setState(() {
                      _navigationBusy = true;
                    });
                    unawaited(() async {
                      try {
                        await _stopSpeaking();
                        if (context.mounted && _pageActive) openTab(context, index);
                      } catch (error) {
                        debugPrint('Gagal membuka tab: $error');
                      } finally {
                        if (context.mounted)
                          setState(() {
                            _navigationBusy = false;
                          });
                      }
                    }());
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// VOCABULARY STATUS
// ==========================================

enum VocabStatus { review, learning, mastered }

// ==========================================
// VOCABULARY MODEL
// ==========================================

WordLevel _wordLevel(VocabStatus status) => switch (status) {
  VocabStatus.learning => WordLevel.newWord,
  VocabStatus.review => WordLevel.review,
  VocabStatus.mastered => WordLevel.mastered,
};

class VocabCard {
  final String id;
  final String english;
  final String indonesia;
  final String example;
  final String exampleIndonesia;
  final String wordType;
  final String pronunciation;

  VocabStatus status;

  VocabCard(
    this.english,
    this.indonesia,
    this.example, {
    this.id = '',
    this.exampleIndonesia = '',
    this.wordType = '',
    this.pronunciation = '',
    this.status = VocabStatus.review,
  });

  factory VocabCard.fromStudyWord(StudyWord word) => VocabCard(
    word.word,
    word.meaning,
    word.exampleEnglish,
    id: word.id,
    exampleIndonesia: word.exampleIndonesia,
    wordType: word.wordType,
    pronunciation: word.pronunciation,
    status: switch (word.level) {
      WordLevel.newWord => VocabStatus.learning,
      WordLevel.review => VocabStatus.review,
      WordLevel.mastered => VocabStatus.mastered,
    },
  );
}

// ==========================================
// VOCABULARY EDITOR SHEET
// ==========================================

class _VocabularyEditorSheet extends StatefulWidget {
  final VocabCard? existing;
  final List<VocabCard> vocabulary;

  const _VocabularyEditorSheet({
    required this.existing,
    required this.vocabulary,
  });

  @override
  State<_VocabularyEditorSheet> createState() => _VocabularyEditorSheetState();
}

class _VocabularyEditorSheetState extends State<_VocabularyEditorSheet> {
  // ==========================================
  // SISTEM TEMA TERPUSAT
  // ==========================================

  AppThemeColors get colors => context.appColors;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _englishController;
  late final TextEditingController _indonesiaController;
  late final TextEditingController _exampleController;

  String? _duplicateError;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();

    _englishController = TextEditingController(
      text: widget.existing?.english ?? '',
    );

    _indonesiaController = TextEditingController(
      text: widget.existing?.indonesia ?? '',
    );

    _exampleController = TextEditingController(
      text: widget.existing?.example ?? '',
    );
  }

  @override
  void dispose() {
    _englishController.dispose();
    _indonesiaController.dispose();
    _exampleController.dispose();

    super.dispose();
  }

  // ==========================================
  // SAVE
  // ==========================================

  void _submit() {
    if (_submitted || !_formKey.currentState!.validate()) {
      return;
    }

    final english = _englishController.text.trim();

    final indonesia = _indonesiaController.text.trim();

    final duplicate = widget.vocabulary.any(
      (word) =>
          word.id != widget.existing?.id &&
          word.english.trim().toLowerCase() == english.toLowerCase() &&
          word.indonesia.trim().toLowerCase() == indonesia.toLowerCase(),
    );

    if (duplicate) {
      setState(() {
        _duplicateError = 'Kosakata tersebut sudah tersimpan.';
      });

      return;
    }

    _submitted = true;
    Navigator.pop(
      context,
      VocabCard(
        english,
        indonesia,
        _exampleController.text.trim(),
        status: widget.existing?.status ?? VocabStatus.learning,
      ),
    );
  }

  // ==========================================
  // INPUT FIELD
  // ==========================================

  Widget _buildEditorField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool requiredField = false,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      textCapitalization: TextCapitalization.none,
      onChanged: (_) {
        if (_duplicateError != null) {
          setState(() {
            _duplicateError = null;
          });
        }
      },
      style: TextStyle(color: colors.ink, fontSize: 13),
      validator: requiredField
          ? (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Bagian ini wajib diisi.';
              }

              return null;
            }
          : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: TextStyle(color: colors.muted, fontSize: 12),
        hintStyle: TextStyle(color: colors.muted, fontSize: 12),
        prefixIcon: Icon(icon, color: colors.muted, size: 20),
        filled: true,
        fillColor: colors.background,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 17,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(color: colors.primary, width: 1.4),
        ),
      ),
    );
  }

  // ==========================================
  // BUILD EDITOR
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(23, 12, 23, 24 + keyboardHeight),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                widget.existing == null ? 'Tambah kosakata' : 'Edit kosakata',
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Perluas koleksi kata yang ingin kamu pelajari.',
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 23),
              _buildEditorField(
                controller: _englishController,
                label: 'Bahasa Inggris',
                hint: 'Masukkan kata bahasa Inggris',
                icon: Icons.translate_rounded,
                requiredField: true,
              ),
              const SizedBox(height: 14),
              _buildEditorField(
                controller: _indonesiaController,
                label: 'Arti dalam Bahasa Indonesia',
                hint: 'Masukkan arti kata',
                icon: Icons.text_fields_rounded,
                requiredField: true,
              ),
              const SizedBox(height: 14),
              _buildEditorField(
                controller: _exampleController,
                label: 'Contoh kalimat (opsional)',
                hint: 'Masukkan contoh penggunaan kata',
                icon: Icons.notes_rounded,
                maxLines: 3,
              ),
              if (_duplicateError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _duplicateError!,
                  style: TextStyle(color: colors.error, fontSize: 12),
                ),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: _submit,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text(
                    'Simpan kosakata',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    elevation: 0,
                    backgroundColor: colors.brandPrimary,
                    foregroundColor: colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// VOCABULARY REVIEW SESSION
// ==========================================

class _VocabularyReviewSession extends StatefulWidget {
  final List<VocabCard> cards;

  final Future<void> Function(VocabCard word, VocabStatus status) onRated;

  const _VocabularyReviewSession({required this.cards, required this.onRated});

  @override
  State<_VocabularyReviewSession> createState() =>
      _VocabularyReviewSessionState();
}

class _VocabularyReviewSessionState extends State<_VocabularyReviewSession> {
  // ==========================================
  // SISTEM TEMA TERPUSAT
  // ==========================================

  AppThemeColors get colors => context.appColors;

  int _index = 0;
  int _mastered = 0;
  int _learning = 0;
  int _review = 0;

  bool _saving = false;

  bool get _finished => _index >= widget.cards.length;

  // ==========================================
  // REVIEW RATING
  // ==========================================

  Future<void> _rate(VocabStatus status) async {
    if (_saving || _finished) {
      return;
    }

    final word = widget.cards[_index];

    setState(() {
      _saving = true;
    });

    try {
      await widget.onRated(word, status);

      if (!mounted) return;

      setState(() {
        switch (status) {
          case VocabStatus.mastered:
            _mastered++;
            break;

          case VocabStatus.learning:
            _learning++;
            break;

          case VocabStatus.review:
            _review++;
            break;
        }

        _index++;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Hasil review gagal disimpan. Coba lagi.'),
          ),
        );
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
  // FORMAT WORD
  // ==========================================

  String _displayWord(String value) {
    final text = value.trim();

    if (text.isEmpty) return '';

    if (text == text.toUpperCase()) {
      final lower = text.toLowerCase();

      return lower[0].toUpperCase() + lower.substring(1);
    }

    return text;
  }

  // ==========================================
  // REVIEW FLASHCARD
  // ==========================================

  Widget _buildReviewCard(VocabCard word) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 280),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: colors.brandPrimary.withValues(alpha: 0.22),
            blurRadius: 25,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Material(
        color: colors.transparent,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(gradient: colors.primaryGradient),
          child: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  color: colors.white.withValues(alpha: 0.88),
                  size: 25,
                ),
                const SizedBox(height: 18),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Column(
                    key: ValueKey(word.id),
                    children: [
                      Text(
                        'BAHASA INGGRIS',
                        style: TextStyle(
                          color: colors.white.withValues(alpha: 0.88),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _displayWord(word.english),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.white,
                          fontSize: 29,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                      if (word.wordType.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          word.wordType,
                          style: TextStyle(
                            color: colors.white.withValues(alpha: 0.88),
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Divider(color: colors.white.withValues(alpha: 0.30)),
                      const SizedBox(height: 14),
                      Text(
                        'BAHASA INDONESIA',
                        style: TextStyle(
                          color: colors.white.withValues(alpha: 0.88),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        word.indonesia,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.white,
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                      if (word.example.trim().isNotEmpty ||
                          word.exampleIndonesia.trim().isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Text(
                          'CONTOH KALIMAT',
                          style: TextStyle(
                            color: colors.white.withValues(alpha: 0.88),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (word.example.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            word.example,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.white,
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                        ],
                        if (word.exampleIndonesia.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            word.exampleIndonesia,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.white.withValues(alpha: 0.88),
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ],
                    ],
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
  // RATING BUTTON
  // ==========================================

  Widget _buildRatingButton({
    required String label,
    required IconData icon,
    required Color color,
    required Color fill,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          onTap: _saving ? null : onTap,
          borderRadius: BorderRadius.circular(19),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 18),
            child: Column(
              children: [
                Icon(icon, color: color, size: 26),
                const SizedBox(height: 8),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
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
  // REVIEW RESULT
  // ==========================================

  Widget _buildCompleted() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: colors.successBackground,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.emoji_events_rounded,
                color: colors.success,
                size: 53,
              ),
            ),
            const SizedBox(height: 25),
            Text(
              'Review selesai!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.ink,
                fontSize: 27,
                letterSpacing: -0.9,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Terus berlatih untuk memperkuat '
              'penguasaan kosakatamu.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.45),
            ),
            const SizedBox(height: 28),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: colors.border, width: 1.2),
              ),
              child: Column(
                children: [
                  _buildResultRow('Dikuasai', _mastered, colors.success),
                  Divider(height: 23, color: colors.border),
                  _buildResultRow('Sedang belajar', _learning, colors.primary),
                  Divider(height: 23, color: colors.border),
                  _buildResultRow('Perlu review lagi', _review, colors.warning),
                ],
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: const Text(
                  'Kembali ke Library',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // RESULT ROW
  // ==========================================

  Widget _buildResultRow(String label, int value, Color color) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: colors.ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          '$value kata',
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  // ==========================================
  // BUILD REVIEW SCREEN
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final total = widget.cards.length;

    final progress = total == 0 ? 0.0 : _index / total;

    return PopScope<void>(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          backgroundColor: colors.background,
          surfaceTintColor: colors.transparent,
          elevation: 0,
          foregroundColor: colors.ink,
          title: const Text(
            'Review Kosakata',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
        ),
        body: SafeArea(
          child: total == 0
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.style_outlined,
                          color: colors.muted,
                          size: 48,
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Belum ada kosakata',
                          style: TextStyle(
                            color: colors.ink,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tambahkan kosakata terlebih dahulu.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.muted, fontSize: 13),
                        ),
                        const SizedBox(height: 18),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(context);
                          },
                          child: Text(
                            'Kembali ke Library',
                            style: TextStyle(
                              color: colors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : _finished
              ? _buildCompleted()
              : SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Kartu ${_index + 1} dari $total',
                            style: TextStyle(
                              color: colors.muted,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${(progress * 100).round()}%',
                            style: TextStyle(
                              color: colors.primary,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          color: colors.primary,
                          backgroundColor: colors.border,
                        ),
                      ),
                      const SizedBox(height: 30),
                      _buildReviewCard(widget.cards[_index]),
                      const SizedBox(height: 30),
                      Center(
                        child: Text(
                          'Seberapa baik kamu mengingatnya?',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          _buildRatingButton(
                            label: 'Belum hafal',
                            icon: Icons.refresh_rounded,
                            color: colors.warning,
                            fill: colors.warningBackground,
                            onTap: () {
                              _rate(VocabStatus.review);
                            },
                          ),
                          const SizedBox(width: 10),
                          _buildRatingButton(
                            label: 'Masih belajar',
                            icon: Icons.school_outlined,
                            color: colors.primary,
                            fill: colors.selected,
                            onTap: () {
                              _rate(VocabStatus.learning);
                            },
                          ),
                          const SizedBox(width: 10),
                          _buildRatingButton(
                            label: 'Sudah hafal',
                            icon: Icons.check_circle_outline,
                            color: colors.success,
                            fill: colors.successBackground,
                            onTap: () {
                              _rate(VocabStatus.mastered);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
