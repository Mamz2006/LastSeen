import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../nav.dart';
import '../services/learning_store.dart';
import '../services/ocr_pdf_service.dart';
import '../services/pdf_history_store.dart';
import '../services/settings_store.dart';
import '../services/translation_service.dart';
import '../theme/theme_extensions.dart';
import '../widgets/bottom_nav.dart';
import 's09_quiz_setup.dart';

// ==========================================
// LASTSEEN - PDF READER
// Real PDF Document Viewer + Flask AI API
// - Seleksi teks -> POST /translate (MarianMT)
// - Dokumen penuh / PDF scan -> POST /pdf-translate
//   (PyMuPDF + fallback YOLOv8n & TrOCR-small + MarianMT)
// ==========================================

typedef PdfTranslateText = Future<String> Function(
  String text,
  String sourceCode,
  String targetCode,
);

class S07PdfReader extends StatefulWidget {
  final String? filePath;
  final String? fileName;
  final PdfTranslateText? translator;

  const S07PdfReader({
    super.key,
    this.filePath,
    this.fileName,
    this.translator,
  });

  @override
  State<S07PdfReader> createState() => _S07PdfReaderState();
}

class _S07PdfReaderState extends State<S07PdfReader> {
  // ========================================
  // THEME
  // ========================================

  AppThemeColors get colors => context.appColors;

  // ========================================
  // CONTROLLER
  // ========================================

  final PdfViewerController _pdfController = PdfViewerController();
  final TextEditingController _searchController = TextEditingController();
  final FlutterTts _tts = FlutterTts();
  final GlobalKey _viewerKey = GlobalKey();

  PdfTextSearchResult? _searchResult;
  PdfTranslateResult? _cachedPdfTranslation;

  // ========================================
  // STATE
  // ========================================

  File? _pdfFile;
  String _fileName = 'Pembaca PDF';
  String _selectedText = '';
  String? _error;
  Rect? _selectedRegion;

  int _page = 1;
  int _totalPages = 0;
  double _zoom = 1.0;

  bool _loading = false;
  bool _searchOpen = false;
  bool _speaking = false;
  bool _saving = false;
  bool _picking = false;
  bool _translationOpen = false;

  int _audioSession = 0;
  int _documentVersion = 0;

  bool _isAudioSessionActive(int session) {
    return mounted && session == _audioSession;
  }

  bool get _hasSelection => _selectedText.trim().isNotEmpty;

  bool get _documentReady =>
      _pdfFile != null &&
      !_loading &&
      !_picking &&
      _error == null &&
      _totalPages > 0;

  // ========================================
  // LIFECYCLE
  // ========================================

  @override
  void initState() {
    super.initState();

    final path = widget.filePath;

    if (path != null && path.trim().isNotEmpty) {
      _fileName = widget.fileName ?? path.replaceAll('\\', '/').split('/').last;

      if (kIsWeb) {
        _error =
            'Pembacaan PDF lokal melalui browser '
            'belum tersedia.';
        return;
      }

      _loading = true;
      _initializeDocument(path: path, name: _fileName);
    }
  }

  Future<void> _initializeDocument({
    required String path,
    required String name,
  }) async {
    try {
      final history = await PdfHistoryStore.load();
      if (!mounted) return;

      PdfHistoryItem? existingDocument;
      for (final item in history) {
        if (item.path == path) {
          existingDocument = item;
          break;
        }
      }

      final document =
          existingDocument ??
          await PdfHistoryStore.savePdf(sourcePath: path, fileName: name);

      if (!mounted) return;

      setState(() {
        _pdfFile = File(document.path);
        _fileName = document.name;
        _cachedPdfTranslation = null;
        _page = 1;
        _totalPages = 0;
        _zoom = 1.0;
        _selectedText = '';
        _selectedRegion = null;
        _documentVersion++;
        _loading = true;
        _error = null;
      });
    } on FormatException catch (error) {
      debugPrint('Format PDF tidak valid: $error');

      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'File bukan dokumen PDF yang valid.';
      });
    } catch (error) {
      debugPrint('Gagal memuat dokumen PDF: $error');

      if (!mounted) return;

      setState(() {
        _loading = false;
        _error =
            'Dokumen PDF tidak dapat dibuka. '
            'Silakan pilih kembali dokumen.';
      });
    }
  }

  @override
  void dispose() {
    _audioSession++;
    _searchResult?.removeListener(_onSearchChanged);
    _searchResult?.clear();
    _pdfController.dispose();
    _searchController.dispose();
    _tts.stop();

    super.dispose();
  }

  // ========================================
  // SNACKBAR
  // ========================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ========================================
  // PICK PDF FILE
  // ========================================

  Future<void> _pickPdf() async {
    if (_picking || _loading || _saving || _translationOpen) {
      return;
    }

    if (kIsWeb) {
      _showMessage(
        'Pembacaan PDF melalui browser '
        'belum tersedia. Gunakan aplikasi '
        'Android untuk membuka dokumen.',
      );
      return;
    }

    setState(() {
      _picking = true;
    });

    try {
      final selected = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (!mounted || selected == null) return;

      final name = selected.name;
      if (!name.toLowerCase().endsWith('.pdf')) {
        _showMessage(
          'Format file tidak didukung. '
          'Silakan pilih dokumen PDF.',
        );
        return;
      }

      final path = selected.path;
      if (path == null || path.trim().isEmpty) {
        _showMessage('File PDF tidak dapat dibaca.');
        return;
      }

      await _stopAudio();
      if (!mounted) return;

      final document = await PdfHistoryStore.savePdf(
        sourcePath: path,
        fileName: name,
      );

      if (!mounted) return;

      _clearSearch();
      _clearSelection();

      setState(() {
        _pdfFile = File(document.path);
        _fileName = document.name;
        _cachedPdfTranslation = null;
        _page = 1;
        _totalPages = 0;
        _zoom = 1.0;
        _searchOpen = false;
        _speaking = false;
        _selectedText = '';
        _selectedRegion = null;
        _documentVersion++;
        _loading = true;
        _error = null;
      });
    } on FormatException catch (error) {
      debugPrint('Format PDF tidak valid: $error');
      _showMessage('File bukan dokumen PDF yang valid.');
    } on ArgumentError catch (error) {
      debugPrint('Informasi dokumen tidak valid: $error');
      _showMessage('Informasi dokumen PDF tidak valid.');
    } on StateError catch (error) {
      debugPrint('Dokumen tidak tersedia: $error');
      _showMessage(
        'Dokumen PDF tidak tersedia, '
        'kosong, atau tidak dapat disalin.',
      );
    } catch (error) {
      debugPrint('Gagal membuka dokumen PDF: $error');
      _showMessage('Gagal membuka dokumen PDF.');
    } finally {
      if (mounted) {
        setState(() {
          _picking = false;
        });
      }
    }
  }

  // ========================================
  // DOCUMENT CALLBACKS
  // ========================================

  void _onDocumentLoaded(PdfDocumentLoadedDetails details) {
    if (!mounted) return;

    setState(() {
      _totalPages = details.document.pages.count;
      _page = _pdfController.pageNumber > 0 ? _pdfController.pageNumber : 1;
      _loading = false;
      _error = null;
    });
  }

  void _onDocumentFailed(PdfDocumentLoadFailedDetails details) {
    if (!mounted) return;

    debugPrint('Gagal memuat PDF: ${details.error}');

    setState(() {
      _loading = false;
      _error = 'Dokumen PDF tidak dapat dibuka.';
      _totalPages = 0;
      _selectedText = '';
      _selectedRegion = null;
      _searchOpen = false;
    });
  }

  // ========================================
  // PAGE NAVIGATION & ZOOM
  // ========================================

  void _goToPage(int page) {
    if (!_documentReady) return;

    final target = page.clamp(1, _totalPages).toInt();
    _clearSelection();
    _pdfController.jumpToPage(target);
  }

  void _previousPage() {
    if (_page > 1) _goToPage(_page - 1);
  }

  void _nextPage() {
    if (_page < _totalPages) _goToPage(_page + 1);
  }

  void _changeZoom(double amount) {
    if (!_documentReady) return;

    _clearSelection();
    final value = (_zoom + amount).clamp(1.0, 3.0).toDouble();
    _pdfController.zoomLevel = value;

    setState(() {
      _zoom = value;
    });
  }

  void _resetZoom() {
    if (!_documentReady) return;

    _pdfController.zoomLevel = 1.0;
    setState(() {
      _zoom = 1.0;
    });
  }

  // ========================================
  // TEXT SELECTION
  // ========================================

  void _onTextSelectionChanged(PdfTextSelectionChangedDetails details) {
    if (!mounted) return;
    if (_loading || _picking || _error != null) return;

    setState(() {
      _selectedText = details.selectedText?.trim() ?? '';
      _selectedRegion = details.globalSelectedRegion;
    });
  }

  void _clearSelection() {
    if (_pdfFile != null && !_loading && _error == null && _totalPages > 0) {
      _pdfController.clearSelection();
    }

    if (!mounted) return;

    setState(() {
      _selectedText = '';
      _selectedRegion = null;
    });
  }

  // ========================================
  // TRANSLATE SELECTED TEXT (/translate)
  // ========================================

  Future<void> _translateSelected() async {
    if (!_documentReady || _translationOpen || _saving) {
      return;
    }

    final text = _selectedText.trim();
    if (text.isEmpty) {
      _showMessage('Pilih teks pada dokumen terlebih dahulu.');
      return;
    }

    final documentVersion = _documentVersion;

    setState(() {
      _translationOpen = true;
    });

    try {
      await _stopAudio();

      if (!mounted || documentVersion != _documentVersion || !_documentReady) {
        return;
      }

      _clearSelection();

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: colors.transparent,
        builder: (_) => _PdfTranslationSheet(
          sourceText: text,
          translator: widget.translator,
        ),
      );
    } catch (error) {
      debugPrint('Gagal membuka bottom sheet terjemahan: $error');
      _showMessage('Terjemahan tidak dapat dibuka.');
    } finally {
      if (mounted) {
        setState(() {
          _translationOpen = false;
        });
      }
    }
  }

  // ========================================
  // TRANSLATE FULL PDF / SCAN OCR (/pdf-translate)
  // ========================================

  Future<void> _translateFullDocument() async {
    if (!_documentReady || _translationOpen || _saving || _pdfFile == null) {
      return;
    }

    final filePath = _pdfFile!.path;
    final fileName = _fileName;
    final currentPage = _page;
    final documentVersion = _documentVersion;

    setState(() {
      _translationOpen = true;
    });

    try {
      await _stopAudio();

      if (!mounted || documentVersion != _documentVersion || !_documentReady) {
        return;
      }

      _clearSelection();

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: colors.transparent,
        builder: (_) => _PdfDocumentTranslationSheet(
          filePath: filePath,
          fileName: fileName,
          initialPage: currentPage,
          initialResult: _cachedPdfTranslation,
          onTranslated: (result) {
            if (mounted && documentVersion == _documentVersion) {
              _cachedPdfTranslation = result;
            }
          },
        ),
      );
    } catch (error) {
      debugPrint('Gagal membuka terjemahan dokumen PDF: $error');
      _showMessage('Terjemahan dokumen tidak dapat dibuka.');
    } finally {
      if (mounted) {
        setState(() {
          _translationOpen = false;
        });
      }
    }
  }

  // ========================================
  // COPY & SAVE SELECTED TEXT
  // ========================================

  Future<void> _copySelected() async {
    if (!_documentReady) return;

    final text = _selectedText.trim();
    if (text.isEmpty) return;

    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;

      _clearSelection();
      _showMessage('Teks berhasil disalin.');
    } catch (error) {
      debugPrint('Gagal menyalin teks PDF: $error');
      _showMessage('Teks gagal disalin.');
    }
  }

  Future<void> _saveSelected() async {
    if (!_documentReady || _translationOpen) return;

    final text = _selectedText.trim();
    if (text.isEmpty || _saving) return;

    setState(() {
      _saving = true;
    });

    try {
      final meaning = await showDialog<String>(
        context: context,
        builder: (_) => _SaveVocabularyDialog(text: text),
      );

      if (!mounted || meaning == null || meaning.trim().isEmpty) {
        return;
      }

      await LearningStore.addWord(word: text, meaning: meaning.trim());
      if (!mounted) return;

      _clearSelection();
      _showMessage('Kosakata disimpan ke Library.');
    } catch (error) {
      debugPrint('Gagal menyimpan kosakata PDF: $error');
      _showMessage('Kosakata gagal disimpan.');
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  // ========================================
  // AUDIO (TEXT TO SPEECH)
  // ========================================

  Future<void> _stopAudio() async {
    final session = ++_audioSession;

    try {
      await _tts.stop();
    } catch (error) {
      debugPrint('Gagal menghentikan audio PDF: $error');
    } finally {
      if (_isAudioSessionActive(session)) {
        setState(() {
          _speaking = false;
        });
      }
    }
  }

  Future<void> _speakSelected() async {
    if (_speaking) {
      await _stopAudio();
      return;
    }

    if (!_documentReady || _translationOpen) return;

    final text = _selectedText.trim();
    if (text.isEmpty) return;

    final session = ++_audioSession;

    setState(() {
      _speaking = true;
    });

    try {
      await _tts.stop();
      if (!_isAudioSessionActive(session)) return;

      final available = await _tts.isLanguageAvailable('en-US');
      if (!_isAudioSessionActive(session)) return;

      if (available != true) {
        _showMessage('Pelafalan Bahasa Inggris belum tersedia.');
        return;
      }

      await _tts.setLanguage('en-US');
      if (!_isAudioSessionActive(session)) return;

      await _tts.setSpeechRate(SettingsStore.notifier.value.ttsSpeechRate);
      if (!_isAudioSessionActive(session)) return;

      await _tts.setPitch(1.0);
      if (!_isAudioSessionActive(session)) return;

      await _tts.setVolume(1.0);
      if (!_isAudioSessionActive(session)) return;

      await _tts.awaitSpeakCompletion(true);
      if (!_isAudioSessionActive(session)) return;

      await _tts.speak(text);
    } catch (error) {
      debugPrint('Gagal memutar audio PDF: $error');

      if (_isAudioSessionActive(session)) {
        _showMessage('Audio gagal diputar.');
      }
    } finally {
      if (_isAudioSessionActive(session)) {
        setState(() {
          _speaking = false;
        });
      }
    }
  }

  // ========================================
  // SEARCH TEXT
  // ========================================

  void _onSearchChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _searchText(String query) {
    if (!_documentReady) return;

    _searchResult?.removeListener(_onSearchChanged);
    _searchResult?.clear();
    _searchResult = null;

    final value = query.trim();

    if (value.isNotEmpty) {
      _searchResult = _pdfController.searchText(value);
      _searchResult?.addListener(_onSearchChanged);
    }

    setState(() {});
  }

  void _clearSearch() {
    _searchResult?.removeListener(_onSearchChanged);
    _searchResult?.clear();
    _searchResult = null;
    _searchController.clear();
  }

  void _toggleSearch() {
    if (!_documentReady) return;

    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _clearSearch();
      }
    });
  }

  // ========================================
  // BACK & QUIZ
  // ========================================

  Future<void> _goBack() async {
    if (_picking || _saving || _translationOpen) return;

    await _stopAudio();
    if (!mounted) return;

    if (Navigator.of(context).canPop()) {
      Navigator.pop(context);
    } else {
      openTab(context, 1);
    }
  }

  Future<void> _openQuiz() async {
    if (!_documentReady || _translationOpen) return;

    await _stopAudio();
    if (!mounted) return;

    _clearSelection();

    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const S09QuizSetup()),
    );
  }

  // ========================================
  // HEADER PDF
  // ========================================

  Widget _headerButton({
    required IconData icon,
    required VoidCallback? onTap,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(19),
          child: SizedBox(
            width: 49,
            height: 49,
            child: Icon(icon, color: colors.ink, size: 25),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 17),
      child: Row(
        children: [
          _headerButton(
            icon: Icons.arrow_back_ios_new_rounded,
            tooltip: 'Kembali',
            onTap: _picking || _saving || _translationOpen ? null : _goBack,
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _totalPages > 0
                      ? 'PDF · $_totalPages halaman'
                      : 'Dokumen PDF',
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 9),
          Material(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Cari teks',
                  onPressed: _documentReady ? _toggleSearch : null,
                  icon: Icon(
                    _searchOpen ? Icons.close_rounded : Icons.search_rounded,
                    color: colors.ink,
                    size: 25,
                  ),
                ),
                Container(height: 25, width: 1, color: colors.border),
                PopupMenuButton<String>(
                  tooltip: 'Menu PDF',
                  enabled:
                      !_picking && !_loading && !_saving && !_translationOpen,
                  color: colors.surface,
                  icon: Icon(Icons.more_vert_rounded, color: colors.ink),
                  onSelected: (value) {
                    switch (value) {
                      case 'translate_doc':
                        _translateFullDocument();
                        break;
                      case 'open':
                        _pickPdf();
                        break;
                      case 'zoom':
                        _resetZoom();
                        break;
                      case 'first':
                        _goToPage(1);
                        break;
                      case 'last':
                        _goToPage(_totalPages);
                        break;
                    }
                  },
                  itemBuilder: (_) => [
                    if (_documentReady)
                      const PopupMenuItem(
                        value: 'translate_doc',
                        child: Text('Terjemahkan dokumen (OCR)'),
                      ),
                    const PopupMenuItem(
                      value: 'open',
                      child: Text('Buka PDF lain'),
                    ),
                    if (_documentReady) ...[
                      const PopupMenuItem(
                        value: 'zoom',
                        child: Text('Reset zoom'),
                      ),
                      const PopupMenuItem(
                        value: 'first',
                        child: Text('Halaman pertama'),
                      ),
                      const PopupMenuItem(
                        value: 'last',
                        child: Text('Halaman terakhir'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ========================================
  // SEARCH BAR
  // ========================================

  Widget _buildSearchBar() {
    final result = _searchResult;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            Icon(Icons.search_rounded, color: colors.primary),
            const SizedBox(width: 9),
            Expanded(
              child: TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onSubmitted: _searchText,
                decoration: InputDecoration(
                  hintText: 'Cari dalam PDF...',
                  filled: false,
                  border: InputBorder.none,
                  hintStyle: TextStyle(color: colors.muted, fontSize: 13),
                ),
                style: TextStyle(color: colors.ink, fontSize: 13),
              ),
            ),
            if (result != null && result.hasResult)
              Text(
                '${result.currentInstanceIndex}/${result.totalInstanceCount}',
                style: TextStyle(color: colors.muted, fontSize: 11),
              ),
            IconButton(
              tooltip: 'Hasil sebelumnya',
              onPressed: _documentReady && result?.hasResult == true
                  ? () => result!.previousInstance()
                  : null,
              icon: const Icon(Icons.keyboard_arrow_up_rounded),
            ),
            IconButton(
              tooltip: 'Hasil berikutnya',
              onPressed: _documentReady && result?.hasResult == true
                  ? () => result!.nextInstance()
                  : null,
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
            ),
          ],
        ),
      ),
    );
  }

  // ========================================
  // FLOATING SELECTION TOOLBAR
  // ========================================

  Widget _buildSelectionToolbar() {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: AppThemeColors.dark.background,
        borderRadius: BorderRadius.circular(35),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 23,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: colors.brandPrimary,
            borderRadius: BorderRadius.circular(28),
            child: InkWell(
              onTap: _translationOpen ? null : _translateSelected,
              borderRadius: BorderRadius.circular(28),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.translate_rounded,
                      color: colors.white,
                      size: 19,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'Terjemahkan',
                      style: TextStyle(
                        color: colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Simpan kosakata',
            onPressed: _saving || _translationOpen ? null : _saveSelected,
            icon: Icon(
              Icons.bookmark_border_rounded,
              color: colors.white,
              size: 22,
            ),
          ),
          IconButton(
            tooltip: 'Salin teks',
            onPressed: _copySelected,
            icon: Icon(Icons.copy_rounded, color: colors.white, size: 21),
          ),
          IconButton(
            tooltip: _speaking ? 'Hentikan audio' : 'Pelafalan',
            onPressed: _speakSelected,
            icon: Icon(
              _speaking ? Icons.stop_rounded : Icons.volume_up_rounded,
              color: colors.white,
              size: 23,
            ),
          ),
        ],
      ),
    );
  }

  // ========================================
  // ZOOM CONTROL
  // ========================================

  Widget _buildZoomControl() {
    return Container(
      decoration: BoxDecoration(
        color: AppThemeColors.dark.background,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Perkecil',
            onPressed: _zoom > 1 ? () => _changeZoom(-0.25) : null,
            icon: Icon(
              Icons.remove_rounded,
              color: _zoom > 1
                  ? colors.white
                  : colors.white.withValues(alpha: 0.35),
            ),
          ),
          GestureDetector(
            onTap: _resetZoom,
            child: Text(
              '${(_zoom * 100).round()}%',
              style: TextStyle(
                color: colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Perbesar',
            onPressed: _zoom < 3 ? () => _changeZoom(0.25) : null,
            icon: Icon(
              Icons.add_rounded,
              color: _zoom < 3
                  ? colors.white
                  : colors.white.withValues(alpha: 0.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: colors.primary),
          const SizedBox(height: 14),
          Text(
            'Membaca dokumen PDF...',
            style: TextStyle(color: colors.muted, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(25),
        child: Column(
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: colors.selected,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Icon(
                _error == null
                    ? Icons.picture_as_pdf_outlined
                    : Icons.error_outline_rounded,
                color: _error == null ? colors.primary : colors.error,
                size: 44,
              ),
            ),
            const SizedBox(height: 23),
            Text(
              _error == null ? 'Buka dokumen PDF' : 'PDF gagal dibuka',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.ink,
                fontSize: 23,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              _error ??
                  'Pilih dokumen dari perangkat untuk '
                      'membaca dan menerjemahkan teks.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 25),
            ElevatedButton.icon(
              onPressed: _picking || _loading ? null : _pickPdf,
              icon: const Icon(Icons.folder_open_rounded),
              label: Text(_picking ? 'Membuka...' : 'Pilih file PDF'),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.brandPrimary,
                foregroundColor: colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 25,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ========================================
  // PDF VIEWER
  // ========================================

  Widget _buildPdfViewer() {
    if (_pdfFile == null && _loading) {
      return _buildLoadingState();
    }

    if (_pdfFile == null || _error != null) {
      return _buildEmptyState();
    }

    final viewerVersion = _documentVersion;

    return LayoutBuilder(
      builder: (context, constraints) {
        double toolbarTop = 12;

        final renderObject = _viewerKey.currentContext?.findRenderObject();

        if (_selectedRegion != null &&
            renderObject is RenderBox &&
            renderObject.hasSize) {
          final local = renderObject.globalToLocal(_selectedRegion!.topLeft);

          toolbarTop = (local.dy - 65)
              .clamp(
                8.0,
                constraints.maxHeight > 80 ? constraints.maxHeight - 80 : 8.0,
              )
              .toDouble();
        }

        return Stack(
          key: _viewerKey,
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.09),
                        blurRadius: 20,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: SfPdfViewer.file(
                    _pdfFile!,
                    key: ValueKey('${_pdfFile!.path}_$viewerVersion'),
                    controller: _pdfController,
                    enableTextSelection: true,
                    enableDoubleTapZooming: true,
                    canShowTextSelectionMenu: false,
                    canShowPaginationDialog: false,
                    canShowScrollHead: false,
                    canShowScrollStatus: false,
                    maxZoomLevel: 3.0,
                    pageSpacing: 10,
                    onDocumentLoaded: (details) {
                      if (!mounted || viewerVersion != _documentVersion) return;
                      _onDocumentLoaded(details);
                    },
                    onDocumentLoadFailed: (details) {
                      if (!mounted || viewerVersion != _documentVersion) return;
                      _onDocumentFailed(details);
                    },
                    onTextSelectionChanged: (details) {
                      if (!mounted || viewerVersion != _documentVersion) return;
                      _onTextSelectionChanged(details);
                    },
                    onPageChanged: (details) {
                      if (!mounted || viewerVersion != _documentVersion) return;

                      setState(() {
                        _page = details.newPageNumber;
                        _selectedText = '';
                        _selectedRegion = null;
                      });
                    },
                    onZoomLevelChanged: (details) {
                      if (!mounted || viewerVersion != _documentVersion) return;

                      setState(() {
                        _zoom = details.newZoomLevel;
                      });
                    },
                  ),
                ),
              ),
            ),
            if (_loading || _picking)
              Positioned.fill(
                child: Container(
                  color: colors.surface,
                  child: _buildLoadingState(),
                ),
              ),
            if (_documentReady)
              Positioned(right: 27, bottom: 18, child: _buildZoomControl()),
            if (_documentReady && _hasSelection && !_translationOpen)
              Positioned(
                left: 6,
                right: 6,
                top: toolbarTop,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _buildSelectionToolbar(),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  // ========================================
  // PAGINATION & BOTTOM ACTIONS
  // ========================================

  Widget _pageArrow({required IconData icon, required VoidCallback? onTap}) {
    return Material(
      color: onTap != null ? colors.selected : colors.background,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 47,
          height: 47,
          child: Icon(
            icon,
            color: onTap != null ? colors.primary : colors.inactive,
            size: 27,
          ),
        ),
      ),
    );
  }

  Widget _buildPagination() {
    final total = _totalPages > 0 ? _totalPages : 1;
    final current = _page.clamp(1, total).toDouble();

    return Row(
      children: [
        _pageArrow(
          icon: Icons.chevron_left_rounded,
          onTap: _documentReady && _page > 1 ? _previousPage : null,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            children: [
              Text(
                _totalPages > 0
                    ? 'Halaman $_page dari $_totalPages'
                    : 'Belum ada halaman',
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 5,
                  activeTrackColor: colors.primary,
                  inactiveTrackColor: colors.border,
                  thumbColor: colors.brandPrimary,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 7,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 15,
                  ),
                ),
                child: Slider(
                  min: 1,
                  max: total.toDouble(),
                  value: current,
                  divisions: total > 1 ? total - 1 : null,
                  onChanged: _documentReady && total > 1
                      ? (value) {
                          setState(() {
                            _page = value.round();
                          });
                        }
                      : null,
                  onChangeEnd: _documentReady && total > 1
                      ? (value) {
                          _goToPage(value.round());
                        }
                      : null,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 9),
        _pageArrow(
          icon: Icons.chevron_right_rounded,
          onTap: _documentReady && _page < _totalPages ? _nextPage : null,
        ),
      ],
    );
  }

  Widget _buildTranslateButton() {
    final enabled = _documentReady && !_translationOpen && !_saving;
    final label = _hasSelection
        ? 'Terjemahkan terpilih'
        : 'Terjemahkan dokumen';

    return Expanded(
      flex: 5,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          gradient: enabled ? colors.primaryGradient : null,
          color: enabled ? null : colors.border,
          borderRadius: BorderRadius.circular(30),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: colors.brandPrimary.withValues(alpha: 0.22),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: colors.transparent,
          borderRadius: BorderRadius.circular(30),
          child: InkWell(
            onTap: enabled
                ? (_hasSelection ? _translateSelected : _translateFullDocument)
                : null,
            borderRadius: BorderRadius.circular(30),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _hasSelection
                        ? Icons.translate_rounded
                        : Icons.document_scanner_outlined,
                    color: enabled ? colors.white : colors.muted,
                    size: 22,
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: enabled ? colors.white : colors.muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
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

  Widget _buildQuizButton() {
    return Expanded(
      flex: 2,
      child: SizedBox(
        height: 56,
        child: OutlinedButton(
          onPressed: _documentReady && !_translationOpen ? _openQuiz : null,
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.primary,
            side: BorderSide(
              color: colors.primary.withValues(alpha: 0.30),
              width: 1.4,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.school_outlined, size: 23),
              SizedBox(width: 7),
              Flexible(
                child: Text(
                  'Quiz',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomPanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 9, 20, 16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 5,
            width: 57,
            decoration: BoxDecoration(
              color: colors.border,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 12),
          _buildPagination(),
          const SizedBox(height: 8),
          Row(
            children: [
              _buildTranslateButton(),
              const SizedBox(width: 11),
              _buildQuizButton(),
            ],
          ),
        ],
      ),
    );
  }

  // ========================================
  // MAIN SCREEN
  // ========================================

  @override
  Widget build(BuildContext context) {
    final embedded = MainTabShell.isEmbedded(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: embedded,
        child: Column(
          children: [
            _buildHeader(),
            if (_searchOpen) _buildSearchBar(),
            Expanded(child: _buildPdfViewer()),
            if (_pdfFile != null && _error == null) _buildBottomPanel(),
          ],
        ),
      ),
      bottomNavigationBar: embedded
          ? null
          : BottomNav(
              currentIndex: 1,
              onChanged: (index) async {
                if (_picking || _saving || _translationOpen) return;

                await _stopAudio();
                if (!context.mounted) return;
                openTab(context, index);
              },
            ),
    );
  }
}

// ==============================================
// SAVE VOCABULARY DIALOG
// ==============================================

class _SaveVocabularyDialog extends StatefulWidget {
  final String text;

  const _SaveVocabularyDialog({required this.text});

  @override
  State<_SaveVocabularyDialog> createState() => _SaveVocabularyDialogState();
}

class _SaveVocabularyDialogState extends State<_SaveVocabularyDialog> {
  final TextEditingController _meaningController = TextEditingController();

  @override
  void dispose() {
    _meaningController.dispose();
    super.dispose();
  }

  void _submitMeaning() {
    final value = _meaningController.text.trim();
    if (value.isEmpty) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final dialogColors = context.appColors;

    return AlertDialog(
      backgroundColor: dialogColors.surface,
      surfaceTintColor: dialogColors.transparent,
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
      title: Text(
        'Simpan kosakata',
        style: TextStyle(
          color: dialogColors.ink,
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.text,
            style: TextStyle(
              color: dialogColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _meaningController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Arti Bahasa Indonesia',
              hintText: 'Masukkan arti yang benar',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: _submitMeaning,
          style: ElevatedButton.styleFrom(
            backgroundColor: dialogColors.brandPrimary,
            foregroundColor: dialogColors.white,
          ),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

// ==============================================
// PDF TRANSLATION BOTTOM SHEET (TEKS TERPILIH)
// Terhubung ke TranslationService (/translate)
// ==============================================

class _PdfTranslationSheet extends StatefulWidget {
  final String sourceText;
  final PdfTranslateText? translator;

  const _PdfTranslationSheet({required this.sourceText, this.translator});

  @override
  State<_PdfTranslationSheet> createState() => _PdfTranslationSheetState();
}

class _PdfTranslationSheetState extends State<_PdfTranslationSheet> {
  AppThemeColors get colors => context.appColors;

  final FlutterTts _tts = FlutterTts();

  String? _result;
  String? _error;
  String? _feedback;

  bool _loading = false;
  bool _speaking = false;
  bool _saving = false;
  bool _saved = false;

  int _audioSession = 0;

  @override
  void initState() {
    super.initState();

    _loading = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loading = false;
      _translate();
    });
  }

  @override
  void dispose() {
    _audioSession++;
    _tts.stop();
    super.dispose();
  }

  Future<void> _translate() async {
    if (_loading) return;

    final PdfTranslateText translator =
        widget.translator ??
        (text, sourceCode, targetCode) => TranslationService.translate(
          text,
          sourceLang: sourceCode,
          targetLang: targetCode,
        );

    setState(() {
      _loading = true;
      _error = null;
      _feedback = null;
      _result = null;
      _saved = false;
    });

    try {
      final result = (await translator(widget.sourceText, 'en', 'id')).trim();

      if (!mounted) return;

      if (result.isEmpty) {
        throw StateError('Hasil terjemahan kosong.');
      }

      setState(() {
        _result = result;
        _loading = false;
      });

      if (SettingsStore.notifier.value.autoPlayAudio) {
        await _speak();
      }
    } on TranslationException catch (error) {
      debugPrint('Gagal menerjemahkan teks PDF: $error');

      if (mounted) {
        setState(() {
          _error = error.message;
        });
      }
    } catch (error) {
      debugPrint('Gagal menerjemahkan teks PDF: $error');

      if (mounted) {
        setState(() {
          _error = 'Terjemahan gagal. Silakan coba lagi.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _copy() async {
    final result = _result;
    if (result == null) return;

    try {
      await Clipboard.setData(ClipboardData(text: result));
      if (!mounted) return;

      setState(() {
        _feedback = 'Terjemahan disalin.';
      });
    } catch (error) {
      debugPrint('Gagal menyalin terjemahan PDF: $error');

      if (mounted) {
        setState(() {
          _feedback = 'Terjemahan gagal disalin.';
        });
      }
    }
  }

  Future<void> _save() async {
    final result = _result;
    if (result == null || _saving || _saved) return;

    setState(() {
      _saving = true;
      _feedback = null;
    });

    try {
      await LearningStore.addWord(word: widget.sourceText, meaning: result);
      if (!mounted) return;

      setState(() {
        _saved = true;
        _feedback = 'Terjemahan disimpan ke Library.';
      });
    } catch (error) {
      debugPrint('Gagal menyimpan terjemahan PDF: $error');

      if (mounted) {
        setState(() {
          _feedback = 'Gagal menyimpan atau kosakata sudah ada.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  bool _active(int session) {
    return mounted && session == _audioSession;
  }

  Future<void> _speak() async {
    final result = _result;
    if (result == null) return;

    final session = ++_audioSession;
    final wasSpeaking = _speaking;

    setState(() {
      _speaking = !wasSpeaking;
    });

    try {
      await _tts.stop();
      if (!_active(session) || wasSpeaking) return;

      final available = await _tts.isLanguageAvailable('id-ID');
      if (!_active(session)) return;

      if (available != true) {
        setState(() {
          _feedback = 'Pelafalan Bahasa Indonesia belum tersedia.';
        });
        return;
      }

      await _tts.setLanguage('id-ID');
      if (!_active(session)) return;

      await _tts.setSpeechRate(SettingsStore.notifier.value.ttsSpeechRate);
      if (!_active(session)) return;

      await _tts.setPitch(1.0);
      if (!_active(session)) return;

      await _tts.setVolume(1.0);
      if (!_active(session)) return;

      await _tts.awaitSpeakCompletion(true);
      if (!_active(session)) return;

      await _tts.speak(result);
    } catch (error) {
      debugPrint('Gagal memutar terjemahan PDF: $error');

      if (_active(session)) {
        setState(() {
          _feedback = 'Audio gagal diputar.';
        });
      }
    } finally {
      if (_active(session)) {
        setState(() {
          _speaking = false;
        });
      }
    }
  }

  Widget _textCard({
    required String label,
    required String text,
    required Color background,
    required Color accent,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: accent,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          SelectableText(
            text,
            style: TextStyle(color: colors.ink, fontSize: 15, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _action({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    return Expanded(
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.primary,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          side: BorderSide(color: colors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.selected,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.translate_rounded, color: colors.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hasil terjemahan',
                          style: TextStyle(
                            color: colors.ink,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'English → Indonesia',
                          style: TextStyle(color: colors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    icon: Icon(Icons.close_rounded, color: colors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _textCard(
                label: 'TEKS ASLI · ENGLISH',
                text: widget.sourceText,
                background: colors.background,
                accent: colors.muted,
              ),
              const SizedBox(height: 12),
              if (result != null)
                _textCard(
                  label: 'TERJEMAHAN · INDONESIA',
                  text: result,
                  background: colors.selected,
                  accent: colors.primary,
                )
              else if (_loading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  child: Center(
                    child: Column(
                      children: [
                        CircularProgressIndicator(color: colors.primary),
                        const SizedBox(height: 12),
                        Text(
                          'Menerjemahkan...',
                          style: TextStyle(color: colors.muted),
                        ),
                      ],
                    ),
                  ),
                )
              else
                _textCard(
                  label: 'TERJEMAHAN · INDONESIA',
                  text: _error ?? 'Terjemahan belum tersedia.',
                  background: colors.selected,
                  accent: colors.primary,
                ),
              if (_error != null && !_loading)
                TextButton.icon(
                  onPressed: _translate,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Coba lagi'),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _action(
                    icon: Icons.copy_rounded,
                    label: 'Salin',
                    onPressed: result == null ? null : _copy,
                  ),
                  const SizedBox(width: 8),
                  _action(
                    icon: _speaking
                        ? Icons.stop_rounded
                        : Icons.volume_up_rounded,
                    label: _speaking ? 'Hentikan' : 'Dengarkan',
                    onPressed: result == null ? null : _speak,
                  ),
                  const SizedBox(width: 8),
                  _action(
                    icon: _saved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    label: _saved
                        ? 'Tersimpan'
                        : _saving
                        ? 'Menyimpan...'
                        : 'Simpan',
                    onPressed: result == null || _saving || _saved
                        ? null
                        : _save,
                  ),
                ],
              ),
              if (_feedback != null) ...[
                const SizedBox(height: 12),
                Text(
                  _feedback!,
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: colors.primaryGradient,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Material(
                  color: colors.transparent,
                  borderRadius: BorderRadius.circular(26),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(26),
                    onTap: () {
                      Navigator.pop(context);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Lanjut membaca',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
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

// ==============================================
// PDF DOCUMENT TRANSLATION SHEET (DOKUMEN & OCR)
// Terhubung ke OcrPdfService (/pdf-translate)
// ==============================================

class _PdfDocumentTranslationSheet extends StatefulWidget {
  final String filePath;
  final String fileName;
  final int initialPage;
  final PdfTranslateResult? initialResult;
  final ValueChanged<PdfTranslateResult> onTranslated;

  const _PdfDocumentTranslationSheet({
    required this.filePath,
    required this.fileName,
    required this.initialPage,
    required this.onTranslated,
    this.initialResult,
  });

  @override
  State<_PdfDocumentTranslationSheet> createState() =>
      _PdfDocumentTranslationSheetState();
}

class _PdfDocumentTranslationSheetState
    extends State<_PdfDocumentTranslationSheet> {
  AppThemeColors get colors => context.appColors;

  final FlutterTts _tts = FlutterTts();

  PdfTranslateResult? _result;
  String? _error;
  String? _feedback;

  bool _loading = false;
  bool _speaking = false;

  int _selectedPageIndex = 0;
  int _audioSession = 0;

  @override
  void initState() {
    super.initState();

    final cached = widget.initialResult;
    if (cached != null && cached.pages.isNotEmpty) {
      _result = cached;
      _selectedPageIndex = _resolveInitialIndex(cached);
    } else {
      _loading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _loading = false;
        _translateDocument();
      });
    }
  }

  @override
  void dispose() {
    _audioSession++;
    _tts.stop();
    super.dispose();
  }

  int _resolveInitialIndex(PdfTranslateResult result) {
    final idx = result.pages.indexWhere(
      (p) => p.pageNumber == widget.initialPage,
    );
    return idx >= 0 ? idx : 0;
  }

  Future<void> _translateDocument() async {
    if (_loading) return;

    if (SettingsStore.notifier.value.isOfflineMode) {
      setState(() {
        _error =
            'Mode Offline sedang aktif, tetapi paket model offline belum '
            'tersedia. Ubah mode ke Otomatis atau Online di Settings.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _feedback = null;
    });

    try {
      final result = await OcrPdfService.translatePdf(
        filePath: widget.filePath,
        filename: widget.fileName,
        sourceLang: 'en',
        targetLang: 'id',
        translate: true,
        maxPages: 10,
      );

      if (!mounted) return;

      if (result.pages.isEmpty) {
        setState(() {
          _error = 'Tidak ditemukan teks yang dapat dibaca pada dokumen PDF.';
        });
        return;
      }

      widget.onTranslated(result);

      setState(() {
        _result = result;
        _selectedPageIndex = _resolveInitialIndex(result);
      });
    } on TranslationException catch (error) {
      debugPrint('Gagal menerjemahkan dokumen PDF: $error');

      if (mounted) {
        setState(() {
          _error = error.message;
        });
      }
    } catch (error) {
      debugPrint('Gagal menerjemahkan dokumen PDF: $error');

      if (mounted) {
        setState(() {
          _error = 'Gagal memproses dokumen PDF. Silakan coba lagi.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  PdfPageTranslation? get _currentPage {
    final pages = _result?.pages;
    if (pages == null || pages.isEmpty) return null;
    final safeIdx = _selectedPageIndex.clamp(0, pages.length - 1).toInt();
    return pages[safeIdx];
  }

  bool _active(int session) => mounted && session == _audioSession;

  Future<void> _stopAudio() async {
    final session = ++_audioSession;
    try {
      await _tts.stop();
    } catch (_) {}
    if (_active(session)) {
      setState(() {
        _speaking = false;
      });
    }
  }

  Future<void> _speakCurrentTranslation() async {
    final text = _currentPage?.translatedText.trim() ?? '';
    if (text.isEmpty) return;

    final session = ++_audioSession;
    final wasSpeaking = _speaking;

    setState(() {
      _speaking = !wasSpeaking;
    });

    try {
      await _tts.stop();
      if (!_active(session) || wasSpeaking) return;

      final available = await _tts.isLanguageAvailable('id-ID');
      if (!_active(session)) return;

      if (available != true) {
        setState(() {
          _feedback = 'Pelafalan Bahasa Indonesia belum tersedia.';
        });
        return;
      }

      await _tts.setLanguage('id-ID');
      if (!_active(session)) return;

      await _tts.setSpeechRate(SettingsStore.notifier.value.ttsSpeechRate);
      if (!_active(session)) return;

      await _tts.setPitch(1.0);
      if (!_active(session)) return;

      await _tts.setVolume(1.0);
      if (!_active(session)) return;

      await _tts.awaitSpeakCompletion(true);
      if (!_active(session)) return;

      await _tts.speak(text);
    } catch (error) {
      debugPrint('Gagal memutar audio dokumen PDF: $error');

      if (_active(session)) {
        setState(() {
          _feedback = 'Audio gagal diputar.';
        });
      }
    } finally {
      if (_active(session)) {
        setState(() {
          _speaking = false;
        });
      }
    }
  }

  Future<void> _copyText(String text, String message) async {
    if (text.trim().isEmpty) return;

    try {
      await Clipboard.setData(ClipboardData(text: text.trim()));
      if (!mounted) return;
      setState(() {
        _feedback = message;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _feedback = 'Teks gagal disalin.';
        });
      }
    }
  }

  Widget _textCard({
    required String label,
    required String text,
    required Color background,
    required Color accent,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: accent,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          SelectableText(
            text.isEmpty ? 'Tidak ada teks pada halaman ini.' : text,
            style: TextStyle(color: colors.ink, fontSize: 14, height: 1.55),
          ),
        ],
      ),
    );
  }

  Widget _action({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    return Expanded(
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.primary,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          side: BorderSide(color: colors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final page = _currentPage;
    final isOcr = page?.extractionMethod == 'ocr_fallback';

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.selected,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.document_scanner_outlined,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Terjemahan Dokumen',
                          style: TextStyle(
                            color: colors.ink,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          widget.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: colors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    icon: Icon(Icons.close_rounded, color: colors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_loading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Column(
                      children: [
                        CircularProgressIndicator(color: colors.primary),
                        const SizedBox(height: 14),
                        Text(
                          'Mengekstrak & menerjemahkan PDF...',
                          style: TextStyle(
                            color: colors.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'PyMuPDF / OCR (YOLOv8n + TrOCR) + MarianMT',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                )
              else if (_error != null) ...[
                _textCard(
                  label: 'TERJEMAHAN DOKUMEN',
                  text: _error!,
                  background: colors.selected,
                  accent: colors.primary,
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _translateDocument,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Coba lagi'),
                ),
              ] else if (result != null && page != null) ...[
                if (result.pages.length > 1) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: List.generate(result.pages.length, (idx) {
                        final item = result.pages[idx];
                        final selected = idx == _selectedPageIndex;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text('Hal ${item.pageNumber}'),
                            selected: selected,
                            onSelected: (_) {
                              _stopAudio();
                              setState(() {
                                _selectedPageIndex = idx;
                                _feedback = null;
                              });
                            },
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.selected,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        isOcr
                            ? 'Metode: OCR (YOLOv8n + TrOCR)'
                            : 'Metode: Teks Digital (PyMuPDF)',
                        style: TextStyle(
                          color: colors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (result.totalPages > result.processedPages)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: colors.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.border),
                        ),
                        child: Text(
                          '${result.processedPages} dari ${result.totalPages} halaman',
                          style: TextStyle(color: colors.muted, fontSize: 11),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                _textCard(
                  label: 'TEKS ASLI · HALAMAN ${page.pageNumber}',
                  text: page.originalText,
                  background: colors.background,
                  accent: colors.muted,
                ),
                const SizedBox(height: 12),
                _textCard(
                  label: 'TERJEMAHAN · INDONESIA',
                  text: page.translatedText,
                  background: colors.selected,
                  accent: colors.primary,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _action(
                      icon: Icons.copy_all_rounded,
                      label: 'Salin asli',
                      onPressed: page.originalText.trim().isEmpty
                          ? null
                          : () => _copyText(
                              page.originalText,
                              'Teks asli halaman ${page.pageNumber} disalin.',
                            ),
                    ),
                    const SizedBox(width: 8),
                    _action(
                      icon: Icons.copy_rounded,
                      label: 'Salin hasil',
                      onPressed: page.translatedText.trim().isEmpty
                          ? null
                          : () => _copyText(
                              page.translatedText,
                              'Terjemahan halaman ${page.pageNumber} disalin.',
                            ),
                    ),
                    const SizedBox(width: 8),
                    _action(
                      icon: _speaking
                          ? Icons.stop_rounded
                          : Icons.volume_up_rounded,
                      label: _speaking ? 'Hentikan' : 'Dengarkan',
                      onPressed: page.translatedText.trim().isEmpty
                          ? null
                          : _speakCurrentTranslation,
                    ),
                  ],
                ),
              ],
              if (_feedback != null) ...[
                const SizedBox(height: 12),
                Text(
                  _feedback!,
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: colors.primaryGradient,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Material(
                  color: colors.transparent,
                  borderRadius: BorderRadius.circular(26),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(26),
                    onTap: () {
                      Navigator.pop(context);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Lanjut membaca',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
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