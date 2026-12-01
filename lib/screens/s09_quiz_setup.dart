import 'package:flutter/material.dart';

import '../nav.dart';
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
  // DESIGN SYSTEM LASTSEEN
  // ==========================================

  static const Color primary = Color(0xFF4664F2);
  static const Color purple = Color(0xFF704CF7);
  static const Color ink = Color(0xFF171C31);
  static const Color muted = Color(0xFF8791AC);
  static const Color background = Color(0xFFF5F7FD);
  static const Color border = Color(0xFFE3E8F5);
  static const Color lightBlue = Color(0xFFE9EEFF);
  static const Color green = Color(0xFF15A879);
  static const Color red = Color(0xFFE73752);

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF4265F0),
      Color(0xFF5654F2),
      Color(0xFF7448F8),
    ],
  );

  // ==========================================
  // TYPOGRAPHY
  // Mengikuti font global ThemeData
  // ==========================================

  static const TextStyle pageTitleStyle = TextStyle(
    color: ink,
    fontSize: 27,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.9,
  );

  static const TextStyle subtitleStyle = TextStyle(
    color: muted,
    fontSize: 13,
    height: 1.4,
  );

  static const TextStyle sectionTitleStyle = TextStyle(
    color: ink,
    fontSize: 18,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
  );

  static const TextStyle itemTitleStyle = TextStyle(
    color: ink,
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
  void didUpdateWidget(covariant S09QuizSetup oldWidget) {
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
          color: const Color(0xFF8995BC).withValues(alpha: 0.10),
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
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          elevation: 2,
          shadowColor: const Color(0x178D9AB7),
          child: InkWell(
            onTap: _generating ? null : _goBack,
            borderRadius: BorderRadius.circular(18),
            child: const SizedBox(
              width: 49,
              height: 49,
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: ink,
                size: 24,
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
                'Smart Quiz',
                style: pageTitleStyle,
              ),
              SizedBox(height: 4),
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
        gradient: primaryGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: 0.25),
            blurRadius: 25,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -65,
            right: -55,
            child: Container(
              width: 195,
              height: 195,
              decoration: BoxDecoration(
                color: Colors.white.withValues(
                  alpha: 0.08,
                ),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            bottom: -95,
            right: 70,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                color: Colors.white.withValues(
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
                    color: Colors.white.withValues(
                      alpha: 0.20,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
                const SizedBox(width: 16),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kuis Kosakata',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Tingkatkan pemahaman bahasamu '
                        'melalui pilihan ganda.',
                        style: TextStyle(
                          color: Color(0xFFE5E7FF),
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
        color: selected ? const Color(0xFFEDF0FF) : Colors.transparent,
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
                    color: selected ? primary : lightBlue,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    icon,
                    color: selected ? Colors.white : primary,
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
                  color: selected ? primary : const Color(0xFFCBD2E1),
                  size: 25,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSourceCard() {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: border),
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
          const Padding(
            padding: EdgeInsets.only(
              left: 70,
              right: 12,
            ),
            child: Divider(
              color: border,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: border),
        boxShadow: _cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.category_outlined,
                color: primary,
                size: 21,
              ),
              SizedBox(width: 9),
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
            const Text(
              'Belum ada topik Phrasebook yang tersedia.',
              style: subtitleStyle,
            )
          else
            DropdownButtonFormField<String>(
              key: ValueKey(_selectedTopicId),
              initialValue: _selectedTopicId,
              isExpanded: true,
              dropdownColor: Colors.white,
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: primary,
              ),
              style: const TextStyle(
                color: ink,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: background,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: const BorderSide(color: border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: const BorderSide(color: border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: const BorderSide(color: primary),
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
        color: const Color(0xFFEDF0FF),
        borderRadius: BorderRadius.circular(23),
        border: Border.all(
          color: primary,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: primary,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.format_list_bulleted_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pilihan Ganda',
                  style: itemTitleStyle,
                ),
                SizedBox(height: 4),
                Text(
                  'Pilih satu jawaban yang benar',
                  style: subtitleStyle,
                ),
              ],
            ),
          ),
          const Icon(
            Icons.check_circle_rounded,
            color: primary,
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
          color: selected ? const Color(0xFFEDF0FF) : Colors.white,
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
                  color: selected ? primary : border,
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
                            color: selected ? primary : ink,
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                          ),
                        ),
                        const SizedBox(width: 5),
                        const Text(
                          'soal',
                          style: TextStyle(
                            color: muted,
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
                    style: const TextStyle(
                      color: muted,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: border),
        boxShadow: _cardShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: lightBlue,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.wifi_off_rounded,
              color: primary,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kuis Offline',
                  style: itemTitleStyle,
                ),
                SizedBox(height: 4),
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

    final color = available ? green : muted;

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
        color: const Color(0xFFFFEBEF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: red,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _error ?? '',
              style: const TextStyle(
                color: red,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ),
          IconButton(
            onPressed: () {
              setState(() => _error = null);
            },
            icon: const Icon(
              Icons.close_rounded,
              color: red,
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
      style: const TextStyle(
        color: muted,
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
        gradient: primaryGradient,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: purple.withValues(alpha: 0.25),
            blurRadius: 23,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          onTap: _generating ? null : _startQuiz,
          borderRadius: BorderRadius.circular(30),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_generating) ...[
                  const SizedBox(
                    width: 21,
                    height: 21,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Text(
                  _generating ? 'Menyiapkan Quiz...' : 'Mulai Quiz',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (!_generating) ...[
                  const SizedBox(width: 12),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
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
        backgroundColor: background,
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
              // HEADER
              _buildHeader(),

              const SizedBox(height: 24),

              // HERO CARD
              _buildHeroCard(),

              const SizedBox(height: 25),

              // SUMBER SOAL
              _sectionTitle('Sumber soal'),

              const SizedBox(height: 12),

              _buildSourceCard(),

              // TOPIK PHRASEBOOK
              if (_selectedSource == QuizSource.phrasebook) ...[
                const SizedBox(height: 14),
                _buildTopicSelector(),
              ],

              const SizedBox(height: 23),

              // JENIS LATIHAN
              _sectionTitle('Jenis latihan'),

              const SizedBox(height: 12),

              _buildQuizType(),

              const SizedBox(height: 23),

              // JUMLAH SOAL
              _sectionTitle('Jumlah soal'),

              const SizedBox(height: 12),

              _buildQuestionCounts(),

              const SizedBox(height: 14),

              _buildAvailability(),

              const SizedBox(height: 20),

              // OFFLINE
              _buildOfflineCard(),

              const SizedBox(height: 22),

              // ERROR
              if (_error != null) ...[
                _buildErrorBanner(),
                const SizedBox(height: 15),
              ],

              // RINGKASAN
              _buildQuizSummary(),

              const SizedBox(height: 12),

              // MULAI QUIZ
              _buildStartButton(),

              const SizedBox(height: 8),
            ],
          ),
        ),

        // ======================================
        // BOTTOM NAVIGATION
        // Hindari navigasi ganda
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
