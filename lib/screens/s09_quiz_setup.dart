import 'package:flutter/material.dart';

import '../nav.dart';
import '../theme/theme_extensions.dart';
import '../widgets/bottom_nav.dart';

// ==============================================
// LASTSEEN - SMART QUIZ
// ==============================================
// - Mengacu pada SRS KF-60 sampai KF-66.
// - Sumber soal Kamus dan Phrasebook.
// - Jenis latihan pilihan ganda.
// - Jumlah soal berdasarkan pilihan pengguna.
// - Tidak menggunakan data dummy.
// - Font mengikuti tema global LastSeen.
// - Mendukung Light Mode dan Dark Mode.
//
// UPDATE:
// - Validasi ketersediaan jumlah soal.
// - Jumlah soal yang tidak tersedia dinonaktifkan.
// - Penyesuaian otomatis jumlah soal.
// - Validasi topik Phrasebook.
// - Pencegahan ID topik ganda.
// - Status tombol Mulai Quiz.
// - Informasi kesiapan materi offline.
// - Pencegahan navigasi ketika menyiapkan Quiz.
//
// Integrasi materi asli dilakukan melalui
// dictionaryCount, phraseTopics, dan onStartQuiz.
// ==============================================

enum QuizSource { dictionary, phrasebook }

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

// ==============================================
// CALLBACK MEMULAI QUIZ
//
// Digunakan untuk menghubungkan halaman
// Quiz Setup dengan sistem Quiz asli.
// ==============================================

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

  TextStyle get subtitleStyle =>
      TextStyle(color: colors.muted, fontSize: 13, height: 1.4);

  TextStyle get sectionTitleStyle => TextStyle(
    color: colors.ink,
    fontSize: 18,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
  );

  TextStyle get itemTitleStyle =>
      TextStyle(color: colors.ink, fontSize: 15, fontWeight: FontWeight.w800);

  // ==========================================
  // KONFIGURASI JUMLAH SOAL
  //
  // Pilihan jumlah soal mengikuti desain asli.
  //
  // Tidak menambah pilihan yang tidak
  // ditentukan sebelumnya.
  // ==========================================

  static const List<int> _questionOptions = [5, 10, 15];

  // ==========================================
  // STATE
  // ==========================================

  QuizSource _selectedSource = QuizSource.dictionary;

  int? _selectedQuestionCount = 5;

  String? _selectedTopicId;

  bool _generating = false;

  String? _error;

  // ==========================================
  // DATA TOPIK PHRASEBOOK
  //
  // Mencegah:
  // - ID kosong.
  // - Nama topik kosong.
  // - ID topik ganda.
  // - Jumlah soal negatif.
  //
  // Tidak membuat topik atau materi dummy.
  // ==========================================

  List<QuizPhraseTopic> get _topics {
    final topics = <QuizPhraseTopic>[];

    final usedIds = <String>{};

    for (final topic in widget.phraseTopics) {
      if (topic.id.trim().isEmpty || topic.name.trim().isEmpty) {
        continue;
      }

      if (!usedIds.add(topic.id)) {
        continue;
      }

      topics.add(
        QuizPhraseTopic(
          id: topic.id,
          name: topic.name.trim(),
          questionCount: topic.questionCount < 0 ? 0 : topic.questionCount,
        ),
      );
    }

    return topics;
  }

  // ==========================================
  // TOPIK YANG DIPILIH
  // ==========================================

  QuizPhraseTopic? get _selectedTopic {
    for (final topic in _topics) {
      if (topic.id == _selectedTopicId) {
        return topic;
      }
    }

    return null;
  }

  // ==========================================
  // JUMLAH MATERI KAMUS
  // ==========================================

  int get _dictionaryCount {
    return widget.dictionaryCount < 0 ? 0 : widget.dictionaryCount;
  }

  // ==========================================
  // JUMLAH MATERI PHRASEBOOK
  // ==========================================

  int get _phraseCount {
    return _topics.fold<int>(0, (total, topic) => total + topic.questionCount);
  }

  // ==========================================
  // JUMLAH MATERI TERSEDIA
  //
  // Kamus:
  // Menggunakan jumlah materi Kamus.
  //
  // Phrasebook:
  // Menggunakan jumlah materi dari topik
  // yang sedang dipilih.
  // ==========================================

  int get _availableCount {
    if (_selectedSource == QuizSource.dictionary) {
      return _dictionaryCount;
    }

    return _selectedTopic?.questionCount ?? 0;
  }

  // ==========================================
  // TOPIK PHRASEBOOK YANG TERSEDIA
  // ==========================================

  bool get _hasAvailableTopics {
    return _topics.any((topic) => topic.questionCount > 0);
  }

  // ==========================================
  // JUMLAH SOAL YANG DAPAT DIPILIH
  // ==========================================

  List<int> get _availableQuestionOptions {
    return _questionOptions.where((count) => count <= _availableCount).toList();
  }

  bool _isQuestionCountAvailable(int count) {
    return _questionOptions.contains(count) && count <= _availableCount;
  }

  // ==========================================
  // LABEL SUMBER SOAL
  // ==========================================

  String get _sourceLabel {
    if (_selectedSource == QuizSource.dictionary) {
      return 'Kamus';
    }

    return _selectedTopic?.name ?? 'Phrasebook';
  }

  // ==========================================
  // ESTIMASI WAKTU QUIZ
  //
  // Perkiraan 24 detik per soal.
  //
  // Bukan batas waktu pengerjaan.
  // ==========================================

  int get _estimatedMinutes {
    final count = _selectedQuestionCount;

    if (count == null) {
      return 0;
    }

    return (count * 0.4).ceil();
  }

  // ==========================================
  // VALIDASI JUMLAH SOAL
  // ==========================================

  bool get _hasEnoughQuestions {
    final count = _selectedQuestionCount;

    return count != null && _isQuestionCountAvailable(count);
  }

  // ==========================================
  // VALIDASI TOPIK
  // ==========================================

  bool get _hasValidTopic {
    if (_selectedSource == QuizSource.dictionary) {
      return true;
    }

    final topic = _selectedTopic;

    return topic != null && topic.questionCount > 0;
  }

  // ==========================================
  // KESIAPAN SISTEM QUIZ
  //
  // Quiz tidak dapat dimulai jika:
  // - Masih menyiapkan Quiz.
  // - Materi tidak mencukupi.
  // - Topik belum dipilih.
  // - Jumlah soal belum dipilih.
  // - Callback belum terhubung.
  // ==========================================

  bool get _canStartQuiz {
    return !_generating &&
        _hasValidTopic &&
        _hasEnoughQuestions &&
        widget.onStartQuiz != null;
  }

  // ==========================================
  // LIFECYCLE
  // ==========================================

  @override
  void initState() {
    super.initState();

    _syncSelectedTopic();

    // Jika Kamus tidak memenuhi jumlah soal
    // minimum dan Phrasebook memiliki materi
    // yang mencukupi, pilih Phrasebook.

    final minimumCount = _questionOptions.first;

    final phrasebookReady = _topics.any(
      (topic) => topic.questionCount >= minimumCount,
    );

    if (_dictionaryCount < minimumCount && phrasebookReady) {
      _selectedSource = QuizSource.phrasebook;
    } else if (_dictionaryCount == 0 && _hasAvailableTopics) {
      _selectedSource = QuizSource.phrasebook;
    }

    _syncQuestionCount();
  }

  @override
  void didUpdateWidget(covariant S09QuizSetup oldWidget) {
    super.didUpdateWidget(oldWidget);

    // ======================================
    // SINKRONISASI MATERI BARU
    //
    // Jika materi diperbarui dari halaman
    // induk, pastikan topik dan jumlah soal
    // yang dipilih tetap valid.
    // ======================================

    _syncSelectedTopic();

    _syncQuestionCount();

    if (!_generating) {
      _error = null;
    }
  }

  // ==========================================
  // SINKRONISASI TOPIK PHRASEBOOK
  //
  // Prioritas:
  // 1. Pertahankan topik yang masih valid.
  // 2. Pilih topik dengan minimal 5 materi.
  // 3. Pilih topik lain yang memiliki materi.
  // 4. Kosong jika tidak ada topik tersedia.
  // ==========================================

  void _syncSelectedTopic() {
    final selected = _selectedTopic;

    if (selected != null && selected.questionCount > 0) {
      return;
    }

    _selectedTopicId = null;

    for (final topic in _topics) {
      if (topic.questionCount >= _questionOptions.first) {
        _selectedTopicId = topic.id;

        return;
      }
    }

    for (final topic in _topics) {
      if (topic.questionCount > 0) {
        _selectedTopicId = topic.id;

        return;
      }
    }
  }

  // ==========================================
  // SINKRONISASI JUMLAH SOAL
  //
  // Contoh:
  // - Tersedia 15 materi: 5, 10, 15 aktif.
  // - Tersedia 10 materi: 5, 10 aktif.
  // - Tersedia 7 materi: hanya 5 aktif.
  // - Tersedia kurang dari 5: semua nonaktif.
  //
  // Jumlah soal tidak dipilih jika materi
  // belum mencukupi.
  // ==========================================

  void _syncQuestionCount() {
    final available = _availableQuestionOptions;

    if (available.isEmpty) {
      _selectedQuestionCount = null;

      return;
    }

    final selected = _selectedQuestionCount;

    if (selected != null && available.contains(selected)) {
      return;
    }

    // Jika sebelumnya memilih jumlah soal
    // yang lebih besar, gunakan jumlah
    // terbesar yang masih tersedia.

    if (selected != null) {
      _selectedQuestionCount = available.last;

      return;
    }

    // Jika belum pernah memilih jumlah
    // soal, gunakan pilihan terkecil.

    _selectedQuestionCount = available.first;
  }

  // ==========================================
  // PILIH SUMBER SOAL
  // ==========================================

  void _selectSource(QuizSource source) {
    if (_generating) return;

    setState(() {
      _selectedSource = source;

      _error = null;

      if (source == QuizSource.phrasebook) {
        _syncSelectedTopic();
      }

      _syncQuestionCount();
    });
  }

  // ==========================================
  // PILIH TOPIK
  // ==========================================

  void _selectTopic(String? topicId) {
    if (_generating || topicId == null) {
      return;
    }

    final exists = _topics.any(
      (topic) => topic.id == topicId && topic.questionCount > 0,
    );

    if (!exists) return;

    setState(() {
      _selectedTopicId = topicId;

      _error = null;

      _syncQuestionCount();
    });
  }

  // ==========================================
  // PILIH JUMLAH SOAL
  // ==========================================

  void _selectQuestionCount(int count) {
    if (_generating || !_isQuestionCountAvailable(count)) {
      return;
    }

    setState(() {
      _selectedQuestionCount = count;

      _error = null;
    });
  }

  // ==========================================
  // MULAI QUIZ
  //
  // Melakukan validasi ulang meskipun
  // tombol sudah memiliki validasi UI.
  //
  // Tidak menjalankan Quiz dummy.
  // ==========================================

  Future<void> _startQuiz() async {
    if (_generating) return;

    // ======================================
    // VALIDASI TOPIK PHRASEBOOK
    // ======================================

    if (!_hasValidTopic) {
      setState(() {
        _error =
            'Pilih topik Phrasebook '
            'yang memiliki materi soal.';
      });

      return;
    }

    // ======================================
    // VALIDASI MATERI
    // ======================================

    if (_availableCount == 0) {
      setState(() {
        _error =
            'Materi Quiz belum tersedia. '
            'Data Kamus atau Phrasebook '
            'belum dimuat.';
      });

      return;
    }

    final count = _selectedQuestionCount;

    // ======================================
    // VALIDASI JUMLAH SOAL
    // ======================================

    if (count == null || !_isQuestionCountAvailable(count)) {
      setState(() {
        _error =
            'Materi yang tersedia belum '
            'mencukupi untuk jumlah soal '
            'yang dipilih.';
      });

      return;
    }

    // ======================================
    // VALIDASI CALLBACK
    // ======================================

    final startQuiz = widget.onStartQuiz;

    if (startQuiz == null) {
      setState(() {
        _error = 'Sistem Quiz belum terhubung.';
      });

      return;
    }

    // ======================================
    // KONFIGURASI QUIZ
    // ======================================

    final selection = QuizSetupSelection(
      source: _selectedSource,
      topicId: _selectedSource == QuizSource.phrasebook
          ? _selectedTopicId
          : null,
      questionCount: count,
    );

    setState(() {
      _generating = true;

      _error = null;
    });

    try {
      // ====================================
      // MEMULAI QUIZ ASLI
      //
      // Callback bertanggung jawab untuk
      // mengambil materi, membuat soal,
      // dan membuka halaman Quiz Player.
      // ====================================

      await startQuiz(context, selection);
    } catch (error) {
      debugPrint('Gagal memulai Quiz: $error');

      if (mounted) {
        setState(() {
          _error =
              'Quiz gagal dimulai. '
              'Silakan coba lagi.';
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
          shadowColor: colors.muted.withValues(alpha: 0.09),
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
              Text('Smart Quiz', style: pageTitleStyle),

              const SizedBox(height: 4),

              Text(
                'Uji pemahaman kosakata '
                'dan frasamu',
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
  //
  // Desain gradient asli dipertahankan.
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
            color: colors.brandPrimary.withValues(alpha: 0.25),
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
                color: colors.white.withValues(alpha: 0.08),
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
                color: colors.white.withValues(alpha: 0.05),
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
                    color: colors.white.withValues(alpha: 0.20),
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
                          color: colors.white.withValues(alpha: 0.88),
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
    return Text(title, style: sectionTitleStyle);
  }

  // ==========================================
  // PILIHAN SUMBER SOAL
  //
  // Kamus dan Phrasebook tetap dapat dilihat
  // walaupun materi belum tersedia.
  //
  // Pengguna tetap dapat memeriksa setiap
  // sumber soal pada tahap frontend.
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
      enabled: !_generating,
      child: Material(
        color: selected ? colors.selected : colors.transparent,
        borderRadius: BorderRadius.circular(21),
        child: InkWell(
          onTap: _generating ? null : () => _selectSource(source),
          borderRadius: BorderRadius.circular(21),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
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
                      Text(title, style: itemTitleStyle),

                      const SizedBox(height: 4),

                      Text(subtitle, style: subtitleStyle),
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
            padding: const EdgeInsets.only(left: 70, right: 12),
            child: Divider(color: colors.border, height: 1),
          ),

          _sourceOption(
            source: QuizSource.phrasebook,
            title: 'Phrasebook',
            subtitle:
                '${_topics.length} topik · '
                '$_phraseCount materi soal',
            icon: Icons.forum_outlined,
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TOPIK PHRASEBOOK
  //
  // Topik kosong tetap dapat ditampilkan
  // sebagai informasi, tetapi tidak dapat
  // dipilih untuk memulai Quiz.
  // ==========================================

  Widget _buildTopicSelector() {
    final topics = _topics;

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
              Icon(Icons.category_outlined, color: colors.primary, size: 21),

              const SizedBox(width: 9),

              Expanded(
                child: Text('Pilih topik Phrasebook', style: itemTitleStyle),
              ),
            ],
          ),

          const SizedBox(height: 14),

          if (topics.isEmpty)
            Text(
              'Belum ada topik Phrasebook '
              'yang tersedia.',
              style: subtitleStyle,
            )
          else ...[
            DropdownButtonFormField<String>(
              key: ValueKey(_selectedTopicId),

              initialValue: _selectedTopicId,

              isExpanded: true,

              dropdownColor: colors.surface,

              hint: Text('Pilih topik', style: subtitleStyle),

              disabledHint: Text(
                'Belum ada materi topik',
                style: subtitleStyle,
              ),

              icon: Icon(
                Icons.keyboard_arrow_down_rounded,
                color: _hasAvailableTopics && !_generating
                    ? colors.primary
                    : colors.inactive,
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
                  borderSide: BorderSide(color: colors.border),
                ),

                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: colors.border),
                ),

                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: colors.primary),
                ),

                disabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: colors.border),
                ),
              ),

              // ==============================
              // DATA TOPIK ASLI
              // ==============================
              items: topics.map((topic) {
                final available = topic.questionCount > 0;

                return DropdownMenuItem<String>(
                  value: topic.id,
                  enabled: available,
                  child: Text(
                    available
                        ? '${topic.name} '
                              '(${topic.questionCount})'
                        : '${topic.name} (Kosong)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: available ? colors.ink : colors.inactive,
                    ),
                  ),
                );
              }).toList(),

              onChanged: _generating || !_hasAvailableTopics
                  ? null
                  : _selectTopic,
            ),

            // ================================
            // INFORMASI TOPIK KOSONG
            // ================================
            if (!_hasAvailableTopics) ...[
              const SizedBox(height: 10),

              Text(
                'Topik tersedia, tetapi materi '
                'soal belum dimuat.',
                style: subtitleStyle,
              ),
            ],
          ],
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
        border: Border.all(color: colors.primary, width: 1.5),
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
                Text('Pilihan Ganda', style: itemTitleStyle),

                const SizedBox(height: 4),

                Text('Pilih satu jawaban yang benar', style: subtitleStyle),
              ],
            ),
          ),

          Icon(Icons.check_circle_rounded, color: colors.primary, size: 25),
        ],
      ),
    );
  }

  // ==========================================
  // CARD JUMLAH SOAL
  //
  // Jumlah yang melebihi materi tersedia
  // tidak dapat dipilih.
  //
  // Kartu tetap ditampilkan agar desain
  // utama tidak berubah.
  // ==========================================

  Widget _questionCountCard(int count) {
    final available = _isQuestionCountAvailable(count);

    final selected = available && _selectedQuestionCount == count;

    final enabled = available && !_generating;

    final minutes = (count * 0.4).ceil();

    final numberColor = !available
        ? colors.inactive
        : selected
        ? colors.primary
        : colors.ink;

    final captionColor = available ? colors.muted : colors.inactive;

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        enabled: enabled,
        child: Tooltip(
          message: available
              ? '$count soal'
              : 'Materi belum mencukupi '
                    'untuk $count soal',
          child: Material(
            color: selected ? colors.selected : colors.surface,
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              onTap: enabled ? () => _selectQuestionCount(count) : null,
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
                  boxShadow: selected || !available ? null : _cardShadow,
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
                              color: numberColor,
                              fontSize: 27,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                            ),
                          ),

                          const SizedBox(width: 5),

                          Text(
                            'soal',
                            style: TextStyle(
                              color: captionColor,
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
                        color: captionColor,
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
      ),
    );
  }

  // ==========================================
  // PILIHAN JUMLAH SOAL
  // ==========================================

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
  //
  // Tidak mengklaim bahwa Quiz sudah
  // berfungsi offline sebelum integrasi
  // sumber materi lokal selesai.
  // ==========================================

  Widget _buildOfflineCard() {
    String description;

    if (_availableCount == 0) {
      description = 'Materi lokal belum tersedia.';
    } else if (!_hasEnoughQuestions) {
      description =
          'Materi tersedia, tetapi belum '
          'mencukupi untuk memulai Quiz.';
    } else if (widget.onStartQuiz == null) {
      description =
          'Materi tersedia. Sistem Quiz '
          'belum terhubung.';
    } else {
      description =
          'Kuis dirancang menggunakan data lokal. '
          'Kesiapan offline mengikuti '
          'sumber materi yang terhubung.';
    }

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
                Text('Kuis Offline', style: itemTitleStyle),

                const SizedBox(height: 4),

                Text(description, style: subtitleStyle),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // INFORMASI KETERSEDIAAN MATERI
  //
  // Pesan mengikuti kondisi materi,
  // topik, dan jumlah soal sebenarnya.
  // ==========================================

  Widget _buildAvailability() {
    final available = _hasEnoughQuestions && _hasValidTopic;

    final color = available ? colors.success : colors.muted;

    String message;

    if (_selectedSource == QuizSource.phrasebook && _topics.isEmpty) {
      message = 'Topik Phrasebook belum tersedia.';
    } else if (_selectedSource == QuizSource.phrasebook && !_hasValidTopic) {
      message =
          'Belum ada topik yang memiliki '
          'materi soal.';
    } else if (_availableCount == 0) {
      message = 'Materi soal belum tersedia.';
    } else if (_availableCount < _questionOptions.first) {
      message =
          'Tersedia $_availableCount materi. '
          'Minimal diperlukan '
          '${_questionOptions.first} materi '
          'untuk memulai Quiz.';
    } else if (!available) {
      message =
          'Tersedia $_availableCount materi. '
          'Pilih jumlah soal yang tersedia.';
    } else {
      message = '$_availableCount materi soal tersedia.';
    }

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
            message,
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
          Icon(Icons.error_outline_rounded, color: colors.error, size: 22),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              _error ?? '',
              style: TextStyle(color: colors.error, fontSize: 12, height: 1.5),
            ),
          ),

          IconButton(
            tooltip: 'Tutup pesan',
            onPressed: () {
              setState(() {
                _error = null;
              });
            },
            icon: Icon(Icons.close_rounded, color: colors.error, size: 19),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // RINGKASAN QUIZ
  //
  // Jika belum ada jumlah soal yang valid,
  // jangan menampilkan konfigurasi seolah
  // Quiz sudah siap.
  // ==========================================

  Widget _buildQuizSummary() {
    final count = _selectedQuestionCount;

    String summary;

    if (count == null) {
      summary =
          'Pilihan Ganda · $_sourceLabel · '
          'Jumlah soal belum tersedia';
    } else {
      summary =
          'Pilihan Ganda · '
          '$count soal · '
          '$_sourceLabel · '
          '± $_estimatedMinutes mnt';
    }

    return Text(
      summary,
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
  // STATUS TOMBOL MULAI QUIZ
  //
  // Memberikan alasan mengapa Quiz
  // belum dapat dimulai.
  // ==========================================

  String? get _startUnavailableReason {
    if (_generating || _canStartQuiz) {
      return null;
    }

    if (!_hasValidTopic) {
      return 'Pilih topik yang memiliki '
          'materi soal terlebih dahulu.';
    }

    if (_availableCount == 0) {
      return 'Menunggu materi Kamus '
          'atau Phrasebook tersedia.';
    }

    if (!_hasEnoughQuestions) {
      return 'Jumlah materi belum mencukupi.';
    }

    if (widget.onStartQuiz == null) {
      return 'Sistem Quiz belum terhubung.';
    }

    return null;
  }

  Widget _buildStartStatus() {
    final reason = _startUnavailableReason;

    if (reason == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        reason,
        textAlign: TextAlign.center,
        style: TextStyle(color: colors.muted, fontSize: 12, height: 1.4),
      ),
    );
  }

  // ==========================================
  // TOMBOL MULAI QUIZ
  //
  // Aktif:
  // Gradient utama LastSeen.
  //
  // Nonaktif:
  // Warna disabled dari tema terpusat.
  //
  // Loading:
  // Menampilkan indikator proses.
  // ==========================================

  Widget _buildStartButton() {
    final enabled = _canStartQuiz;

    final showGradient = enabled || _generating;

    return Semantics(
      button: true,
      enabled: enabled,
      child: Container(
        width: double.infinity,
        height: 57,
        decoration: BoxDecoration(
          color: showGradient ? null : colors.disabled,

          gradient: showGradient ? colors.primaryGradient : null,

          borderRadius: BorderRadius.circular(30),

          boxShadow: showGradient
              ? [
                  BoxShadow(
                    color: colors.brandSecondary.withValues(alpha: 0.25),
                    blurRadius: 23,
                    offset: const Offset(0, 10),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: colors.transparent,
          borderRadius: BorderRadius.circular(30),
          child: InkWell(
            onTap: enabled ? _startQuiz : null,

            borderRadius: BorderRadius.circular(30),

            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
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
                          color: showGradient
                              ? colors.white
                              : colors.white.withValues(alpha: 0.80),
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      if (!_generating) ...[
                        const SizedBox(width: 12),

                        Icon(
                          Icons.arrow_forward_rounded,
                          color: enabled
                              ? colors.white
                              : colors.white.withValues(alpha: 0.80),
                          size: 25,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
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
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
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
              // STATUS KESIAPAN QUIZ
              // ==================================
              _buildStartStatus(),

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
