import 'package:flutter/material.dart';

import '../nav.dart';
import '../theme/theme_extensions.dart';
import '../widgets/bottom_nav.dart';

// ==============================================
// LASTSEEN - SMART QUIZ
// ==============================================
// - Sesuai SRS KF-60 sampai KF-66
// - Sumber soal Kamus dan Phrasebook
// - Jenis latihan pilihan ganda
// - Jumlah soal berdasarkan pilihan pengguna
// - Tidak menggunakan data dummy
// - Font mengikuti tema global LastSeen
// - Mendukung Light Mode dan Dark Mode
// ==============================================

enum QuizSource {
  dictionary,
  phrasebook,
}

// ==============================================
// KONFIGURASI SESI QUIZ
// ==============================================

class QuizSetupSelection {
  final QuizSource source;
  final String? topicId;
  final int questionCount;

  const QuizSetupSelection({
    required this.source,
    required this.questionCount,
    this.topicId,
  });

  String get quizType => 'pilihan_ganda';
}

// ==============================================
// DATA TOPIK PHRASEBOOK
// ==============================================

class QuizPhraseTopic {
  final String id;
  final String name;
  final int questionCount;

  const QuizPhraseTopic({
    required this.id,
    required this.name,
    required this.questionCount,
  });
}

typedef QuizStartCallback = Future<void> Function(
  BuildContext context,
  QuizSetupSelection selection,
);

// ==============================================
// HALAMAN SMART QUIZ
// ==============================================

class S09QuizSetup extends StatefulWidget {
  final int dictionaryCount;
  final List<QuizPhraseTopic> phraseTopics;
  final QuizStartCallback? onStartQuiz;

  const S09QuizSetup({
    super.key,
    this.dictionaryCount = 0,
    this.phraseTopics = const [],
    this.onStartQuiz,
  });

  @override
  State<S09QuizSetup> createState() => _S09QuizSetupState();
}

class _S09QuizSetupState extends State<S09QuizSetup> {
  // ==========================================
  // SISTEM TEMA TERPUSAT
  // ==========================================

  AppThemeColors get colors => context.appColors;

  // ==========================================
  // TYPOGRAPHY
  // Mengikuti font global ThemeData
  // ==========================================

  TextStyle get pageTitleStyle => TextStyle(
        color: colors.ink,
        fontSize: 27,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.9,
      );

  TextStyle get subtitleStyle => TextStyle(
        color: colors.muted,
        fontSize: 13,
        height: 1.4,
      );

  TextStyle get sectionTitleStyle => TextStyle(
        color: colors.ink,
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      );

  TextStyle get itemTitleStyle => TextStyle(
        color: colors.ink,
        fontSize: 15,
        fontWeight: FontWeight.w800,
      );

  // ==========================================
  // STATE
  // ==========================================

  QuizSource _selectedSource = QuizSource.dictionary;

  int _selectedQuestionCount = 5;

  String? _selectedTopicId;

  bool _generating = false;

  String? _error;

  // ==========================================
  // DATA
  // ==========================================

  List<QuizPhraseTopic> get _topics {
    return widget.phraseTopics;
  }

  QuizPhraseTopic? get _selectedTopic {
    for (final topic in _topics) {
      if (topic.id == _selectedTopicId) {
        return topic;
      }
    }

    return null;
  }

  int get _dictionaryCount {
    return widget.dictionaryCount < 0 ? 0 : widget.dictionaryCount;
  }

  int get _phraseCount {
    return _topics.fold<int>(
      0,
      (total, topic) =>
          total + (topic.questionCount < 0 ? 0 : topic.questionCount),
    );
  }

  int get _availableCount {
    if (_selectedSource == QuizSource.dictionary) {
      return _dictionaryCount;
    }

    final count = _selectedTopic?.questionCount ?? 0;

    return count < 0 ? 0 : count;
  }

  String get _sourceLabel {
    if (_selectedSource == QuizSource.dictionary) {
      return 'Kamus';
    }

    return _selectedTopic?.name ?? 'Phrasebook';
  }

  int get _estimatedMinutes {
    return (_selectedQuestionCount * 0.4).ceil();
  }

  bool get _hasEnoughQuestions {
    return _availableCount >= _selectedQuestionCount;
  }

  // ==========================================
  // LIFECYCLE
  // ==========================================

  @override
  void initState() {
    super.initState();

    if (_topics.isNotEmpty) {
      _selectedTopicId = _topics.first.id;
    }

    if (_dictionaryCount == 0 && _phraseCount > 0) {
      _selectedSource = QuizSource.phrasebook;

      for (final topic in _topics) {
        if (topic.questionCount > 0) {
          _selectedTopicId = topic.id;
          break;
        }
      }
    }
  }

  @override
  void didUpdateWidget(
    covariant S09QuizSetup oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);

    final topicExists = _topics.any(
      (topic) => topic.id == _selectedTopicId,
    );

    if (!topicExists) {
      _selectedTopicId = _topics.isEmpty ? null : _topics.first.id;
    }
  }

  // ==========================================
  // PILIH SUMBER SOAL
  // ==========================================

  void _selectSource(QuizSource source) {
    if (_generating) return;

    setState(() {
      _selectedSource = source;
      _error = null;

      if (source == QuizSource.phrasebook &&
          _selectedTopic == null &&
          _topics.isNotEmpty) {
        _selectedTopicId = _topics.first.id;
      }
    });
  }

  // ==========================================
  // PILIH TOPIK
  // ==========================================

  void _selectTopic(String? topicId) {
    if (_generating || topicId == null) return;

    setState(() {
      _selectedTopicId = topicId;
      _error = null;
    });
  }

  // ==========================================
  // PILIH JUMLAH SOAL
  // ==========================================

  void _selectQuestionCount(int count) {
    if (_generating) return;

    setState(() {
      _selectedQuestionCount = count;
      _error = null;
    });
  }

  // ==========================================
  // MULAI QUIZ
  // ==========================================

  Future<void> _startQuiz() async {
    if (_generating) return;

    if (_selectedSource == QuizSource.phrasebook && _selectedTopic == null) {
      setState(() {
        _error = 'Pilih topik Phrasebook terlebih dahulu.';
      });

      return;
    }

    if (_availableCount == 0) {
      setState(() {
        _error = 'Materi quiz belum tersedia. '
            'Data Kamus atau Phrasebook belum dimuat.';
      });

      return;
    }

    if (!_hasEnoughQuestions) {
      setState(() {
        _error = 'Materi yang tersedia hanya '
            '$_availableCount soal. '
            'Pilih jumlah soal yang lebih sedikit.';
      });

      return;
    }

    final startQuiz = widget.onStartQuiz;

    // Jangan menjalankan quiz dummy.

    if (startQuiz == null) {
      setState(() {
        _error = 'Sistem quiz belum terhubung.';
      });

      return;
    }

    final selection = QuizSetupSelection(
      source: _selectedSource,
      topicId:
          _selectedSource == QuizSource.phrasebook ? _selectedTopicId : null,
      questionCount: _selectedQuestionCount,
    );

    setState(() {
      _generating = true;
      _error = null;
    });

    try {
      await startQuiz(context, selection);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Quiz gagal dimulai. Silakan coba lagi.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _generating = false;
        });
      }
    }
  }

  // ==========================================
  // NAVIGASI KEMBALI
  // ==========================================

  void _goBack() {
    if (_generating) return;

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      openTab(context, 2);
    }
  }

  // ==========================================
  // SHADOW
  // ==========================================

  List<BoxShadow> get _cardShadow => [
        BoxShadow(
          color: colors.muted.withValues(alpha: 0.10),
          blurRadius: 20,
          offset: const Offset(0, 7),
        ),
      ];

  // ==========================================
  // HEADER SMART QUIZ
  // ==========================================

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          elevation: 2,
          shadowColor: colors.muted.withValues(
            alpha: 0.09,
          ),
          child: InkWell(
            onTap: _generating ? null : _goBack,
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
                'Smart Quiz',
                style: pageTitleStyle,
              ),
              const SizedBox(height: 4),
              Text(
                'Uji pemahaman kosakata dan frasamu',
                style: subtitleStyle,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // HERO CARD
  // ==========================================

  Widget _buildHeroCard() {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: colors.primaryGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: colors.brandPrimary.withValues(
              alpha: 0.25,
            ),
            blurRadius: 25,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          // ==================================
          // DEKORASI LINGKARAN ATAS
          // ==================================

          Positioned(
            top: -65,
            right: -55,
            child: Container(
              width: 195,
              height: 195,
              decoration: BoxDecoration(
                color: colors.white.withValues(
                  alpha: 0.08,
                ),
                shape: BoxShape.circle,
              ),
            ),
          ),

          // ==================================
          // DEKORASI LINGKARAN BAWAH
          // ==================================

          Positioned(
            bottom: -95,
            right: 70,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                color: colors.white.withValues(
                  alpha: 0.05,
                ),
                shape: BoxShape.circle,
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: colors.white.withValues(
                      alpha: 0.20,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    color: colors.white,
                    size: 32,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kuis Kosakata',
                        style: TextStyle(
                          color: colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Tingkatkan pemahaman bahasamu '
                        'melalui pilihan ganda.',
                        style: TextStyle(
                          color: colors.white.withValues(
                            alpha: 0.88,
                          ),
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                    ],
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
  // JUDUL BAGIAN
  // ==========================================

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: sectionTitleStyle,
    );
  }

  // ==========================================
  // PILIHAN SUMBER SOAL
  // ==========================================

  Widget _sourceOption({
    required QuizSource source,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final selected = _selectedSource == source;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.selected : colors.transparent,
        borderRadius: BorderRadius.circular(21),
        child: InkWell(
          onTap: _generating ? null : () => _selectSource(source),
          borderRadius: BorderRadius.circular(21),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 13,
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: selected ? colors.brandPrimary : colors.selected,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    icon,
                    color: selected ? colors.white : colors.primary,
                    size: 25,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: itemTitleStyle,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: subtitleStyle,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: selected ? colors.primary : colors.inactive,
                  size: 25,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // CARD SUMBER SOAL
  // ==========================================

  Widget _buildSourceCard() {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: colors.border),
        boxShadow: _cardShadow,
      ),
      child: Column(
        children: [
          _sourceOption(
            source: QuizSource.dictionary,
            title: 'Kamus',
            subtitle: '$_dictionaryCount materi soal',
            icon: Icons.menu_book_rounded,
          ),
          Padding(
            padding: const EdgeInsets.only(
              left: 70,
              right: 12,
            ),
            child: Divider(
              color: colors.border,
              height: 1,
            ),
          ),
          _sourceOption(
            source: QuizSource.phrasebook,
            title: 'Phrasebook',
            subtitle: '${_topics.length} topik · '
                '$_phraseCount materi soal',
            icon: Icons.forum_outlined,
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TOPIK PHRASEBOOK
  // ==========================================

  Widget _buildTopicSelector() {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: colors.border),
        boxShadow: _cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.category_outlined,
                color: colors.primary,
                size: 21,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Pilih topik Phrasebook',
                  style: itemTitleStyle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_topics.isEmpty)
            Text(
              'Belum ada topik Phrasebook yang tersedia.',
              style: subtitleStyle,
            )
          else
            DropdownButtonFormField<String>(
              key: ValueKey(_selectedTopicId),
              initialValue: _selectedTopicId,
              isExpanded: true,
              dropdownColor: colors.surface,
              icon: Icon(
                Icons.keyboard_arrow_down_rounded,
                color: colors.primary,
              ),
              style: TextStyle(
                color: colors.ink,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: colors.background,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(
                    color: colors.border,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(
                    color: colors.border,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(
                    color: colors.primary,
                  ),
                ),
              ),
              items: _topics.map((topic) {
                return DropdownMenuItem<String>(
                  value: topic.id,
                  child: Text(
                    '${topic.name} '
                    '(${topic.questionCount})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: _generating ? null : _selectTopic,
            ),
        ],
      ),
    );
  }

  // ==========================================
  // JENIS LATIHAN
  // Hanya pilihan ganda sesuai SRS
  // ==========================================

  Widget _buildQuizType() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.selected,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(
          color: colors.primary,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: colors.brandPrimary,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              Icons.format_list_bulleted_rounded,
              color: colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pilihan Ganda',
                  style: itemTitleStyle,
                ),
                const SizedBox(height: 4),
                Text(
                  'Pilih satu jawaban yang benar',
                  style: subtitleStyle,
                ),
              ],
            ),
          ),
          Icon(
            Icons.check_circle_rounded,
            color: colors.primary,
            size: 25,
          ),
        ],
      ),
    );
  }

  // ==========================================
  // CARD JUMLAH SOAL
  // ==========================================

  Widget _questionCountCard(int count) {
    final selected = _selectedQuestionCount == count;

    final minutes = (count * 0.4).ceil();

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? colors.selected : colors.surface,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            onTap: _generating ? null : () => _selectQuestionCount(count),
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 13,
                vertical: 16,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: selected ? colors.primary : colors.border,
                  width: selected ? 2 : 1,
                ),
                boxShadow: selected ? null : _cardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '$count',
                          style: TextStyle(
                            color: selected ? colors.primary : colors.ink,
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'soal',
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '± $minutes mnt',
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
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

  Widget _buildQuestionCounts() {
    return Row(
      children: [
        _questionCountCard(5),
        const SizedBox(width: 10),
        _questionCountCard(10),
        const SizedBox(width: 10),
        _questionCountCard(15),
      ],
    );
  }

  // ==========================================
  // INFORMASI QUIZ OFFLINE
  // ==========================================

  Widget _buildOfflineCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: colors.border),
        boxShadow: _cardShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: colors.selected,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              Icons.wifi_off_rounded,
              color: colors.primary,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kuis Offline',
                  style: itemTitleStyle,
                ),
                const SizedBox(height: 4),
                Text(
                  'Soal bersumber dari data lokal perangkat.',
                  style: subtitleStyle,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // INFORMASI KETERSEDIAAN MATERI
  // ==========================================

  Widget _buildAvailability() {
    final available = _hasEnoughQuestions;

    final color = available ? colors.success : colors.muted;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          available
              ? Icons.check_circle_outline_rounded
              : Icons.info_outline_rounded,
          color: color,
          size: 18,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            available
                ? '$_availableCount materi soal tersedia.'
                : _availableCount == 0
                    ? 'Materi soal belum tersedia.'
                    : 'Tersedia $_availableCount materi. '
                        'Jumlah soal yang dipilih belum '
                        'dapat dipenuhi.',
            style: TextStyle(
              color: color,
              fontSize: 12,
              height: 1.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // ERROR BANNER
  // ==========================================

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.errorBackground,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: colors.error,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _error ?? '',
              style: TextStyle(
                color: colors.error,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ),
          IconButton(
            onPressed: () {
              setState(() => _error = null);
            },
            icon: Icon(
              Icons.close_rounded,
              color: colors.error,
              size: 19,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // RINGKASAN QUIZ
  // ==========================================

  Widget _buildQuizSummary() {
    return Text(
      'Pilihan Ganda · '
      '$_selectedQuestionCount soal · '
      '$_sourceLabel · '
      '± $_estimatedMinutes mnt',
      textAlign: TextAlign.center,
      style: TextStyle(
        color: colors.muted,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.5,
      ),
    );
  }

  // ==========================================
  // TOMBOL MULAI QUIZ
  // ==========================================

  Widget _buildStartButton() {
    return Container(
      width: double.infinity,
      height: 57,
      decoration: BoxDecoration(
        gradient: colors.primaryGradient,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: colors.brandSecondary.withValues(
              alpha: 0.25,
            ),
            blurRadius: 23,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: colors.transparent,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          onTap: _generating ? null : _startQuiz,
          borderRadius: BorderRadius.circular(30),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // =================================
                // LOADING
                // =================================

                if (_generating) ...[
                  SizedBox(
                    width: 21,
                    height: 21,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                ],

                // =================================
                // LABEL TOMBOL
                // =================================

                Text(
                  _generating ? 'Menyiapkan Quiz...' : 'Mulai Quiz',
                  style: TextStyle(
                    color: colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                if (!_generating) ...[
                  const SizedBox(width: 12),
                  Icon(
                    Icons.arrow_forward_rounded,
                    color: colors.white,
                    size: 25,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // HALAMAN UTAMA
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final embedded = MainTabShell.isEmbedded(context);

    return PopScope(
      canPop: !_generating,
      child: Scaffold(
        backgroundColor: colors.background,

        body: SafeArea(
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              20,
              18,
              20,
              28,
            ),
            children: [
              // ==================================
              // HEADER
              // ==================================

              _buildHeader(),

              const SizedBox(height: 24),

              // ==================================
              // HERO CARD
              // ==================================

              _buildHeroCard(),

              const SizedBox(height: 25),

              // ==================================
              // SUMBER SOAL
              // ==================================

              _sectionTitle('Sumber soal'),

              const SizedBox(height: 12),

              _buildSourceCard(),

              // ==================================
              // TOPIK PHRASEBOOK
              // ==================================

              if (_selectedSource == QuizSource.phrasebook) ...[
                const SizedBox(height: 14),
                _buildTopicSelector(),
              ],

              const SizedBox(height: 23),

              // ==================================
              // JENIS LATIHAN
              // ==================================

              _sectionTitle('Jenis latihan'),

              const SizedBox(height: 12),

              _buildQuizType(),

              const SizedBox(height: 23),

              // ==================================
              // JUMLAH SOAL
              // ==================================

              _sectionTitle('Jumlah soal'),

              const SizedBox(height: 12),

              _buildQuestionCounts(),

              const SizedBox(height: 14),

              _buildAvailability(),

              const SizedBox(height: 20),

              // ==================================
              // INFORMASI OFFLINE
              // ==================================

              _buildOfflineCard(),

              const SizedBox(height: 22),

              // ==================================
              // ERROR
              // ==================================

              if (_error != null) ...[
                _buildErrorBanner(),
                const SizedBox(height: 15),
              ],

              // ==================================
              // RINGKASAN QUIZ
              // ==================================

              _buildQuizSummary(),

              const SizedBox(height: 12),

              // ==================================
              // MULAI QUIZ
              // ==================================

              _buildStartButton(),

              const SizedBox(height: 8),
            ],
          ),
        ),

        // ======================================
        // BOTTOM NAVIGATION
        // Hindari navigasi ganda.
        // SafeArea tersedia di bottom_nav.dart.
        // ======================================

        bottomNavigationBar: embedded
            ? null
            : BottomNav(
                currentIndex: 2,
                onChanged: (index) {
                  if (!_generating) {
                    openTab(context, index);
                  }
                },
              ),
      ),
    );
  }
}
