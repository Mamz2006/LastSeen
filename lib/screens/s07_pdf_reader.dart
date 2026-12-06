import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../nav.dart';
import '../theme/theme_extensions.dart';
import '../services/settings_store.dart';
import '../services/learning_store.dart';
import '../widgets/bottom_nav.dart';

import 's02_translate_home.dart';
import 's09_quiz_setup.dart';

// ==========================================
// LASTSEEN - PDF READER
// Real PDF Document Viewer
// Light Mode & Dark Mode
//
// Compatible with:
// file_picker 13.4.1
// syncfusion_flutter_pdfviewer 35.2.15
// ==========================================

class S07PdfReader extends StatefulWidget {
  final String? filePath;
  final String? fileName;

  const S07PdfReader({
    super.key,
    this.filePath,
    this.fileName,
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

  bool get _hasSelection => _selectedText.trim().isNotEmpty;

  bool get _documentReady =>
      _pdfFile != null && !_loading && _error == null && _totalPages > 0;

  // ========================================
  // LIFECYCLE
  // ========================================

  @override
  void initState() {
    super.initState();

    final path = widget.filePath;

    if (path != null && path.trim().isNotEmpty) {
      _pdfFile = File(path);

      _fileName = widget.fileName ?? path.split(Platform.pathSeparator).last;

      _loading = true;
    }
  }

  @override
  void dispose() {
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
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ========================================
  // PICK PDF FILE
  //
  // FILE PICKER VERSION 13.4.1
  //
  // Menggunakan FilePicker.pickFile().
  // Tidak lagi menggunakan .platform.
  // ========================================

  Future<void> _pickPdf() async {
    if (_picking) return;

    setState(() {
      _picking = true;
    });

    try {
      final selected = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (!mounted || selected == null) return;

      final path = selected.path;

      if (path == null) {
        _showMessage('File PDF tidak dapat dibaca.');
        return;
      }

      final file = File(path);

      if (!await file.exists()) {
        _showMessage('File PDF tidak ditemukan.');
        return;
      }

      if (await file.length() == 0) {
        _showMessage('File PDF kosong atau rusak.');
        return;
      }

      if (!mounted) return;

      await _tts.stop();

      if (!mounted) return;

      _clearSearch();
      _clearSelection();

      setState(() {
        _pdfFile = file;
        _fileName = selected.name;

        _page = 1;
        _totalPages = 0;

        _zoom = 1.0;

        _loading = true;
        _error = null;
      });
    } catch (_) {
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
  // DOCUMENT LOADED
  // ========================================

  void _onDocumentLoaded(
    PdfDocumentLoadedDetails details,
  ) {
    if (!mounted) return;

    setState(() {
      _totalPages = details.document.pages.count;

      _page = _pdfController.pageNumber > 0 ? _pdfController.pageNumber : 1;

      _loading = false;
      _error = null;
    });
  }

  // ========================================
  // DOCUMENT ERROR
  // ========================================

  void _onDocumentFailed(
    PdfDocumentLoadFailedDetails details,
  ) {
    if (!mounted) return;

    setState(() {
      _loading = false;
      _error = 'Dokumen PDF tidak dapat dibuka.';
      _totalPages = 0;
      _selectedText = '';
      _selectedRegion = null;
    });
  }

  // ========================================
  // PAGE NAVIGATION
  // ========================================

  void _goToPage(int page) {
    if (!_documentReady) return;

    final target = page.clamp(1, _totalPages).toInt();

    _clearSelection();

    _pdfController.jumpToPage(target);
  }

  void _previousPage() {
    if (_page > 1) {
      _goToPage(_page - 1);
    }
  }

  void _nextPage() {
    if (_page < _totalPages) {
      _goToPage(_page + 1);
    }
  }

  // ========================================
  // ZOOM
  // ========================================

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

  void _onTextSelectionChanged(
    PdfTextSelectionChangedDetails details,
  ) {
    if (!mounted) return;

    setState(() {
      _selectedText = details.selectedText?.trim() ?? '';

      _selectedRegion = details.globalSelectedRegion;
    });
  }

  void _clearSelection() {
    _pdfController.clearSelection();

    if (!mounted) return;

    setState(() {
      _selectedText = '';
      _selectedRegion = null;
    });
  }

  // ========================================
  // TRANSLATE SELECTED TEXT
  // ========================================

  Future<void> _translateSelected() async {
    final text = _selectedText.trim();

    if (text.isEmpty) {
      _showMessage(
        'Pilih teks pada dokumen terlebih dahulu.',
      );

      return;
    }

    await _tts.stop();

    if (!mounted) return;

    _clearSelection();

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => S02TranslateHome(
          initialText: text,
        ),
      ),
    );
  }

  // ========================================
  // COPY SELECTED TEXT
  // ========================================

  Future<void> _copySelected() async {
    final text = _selectedText.trim();

    if (text.isEmpty) return;

    await Clipboard.setData(
      ClipboardData(text: text),
    );

    if (!mounted) return;

    _clearSelection();

    _showMessage('Teks berhasil disalin.');
  }

  // ========================================
  // SAVE VOCABULARY
  // ========================================

  Future<void> _saveSelected() async {
    final text = _selectedText.trim();

    if (text.isEmpty || _saving) return;

    final meaningController = TextEditingController();

    String? meaning;

    try {
      meaning = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          final dialogColors = dialogContext.appColors;

          return AlertDialog(
            backgroundColor: dialogColors.surface,
            surfaceTintColor: dialogColors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25),
            ),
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
                  text,
                  style: TextStyle(
                    color: dialogColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: meaningController,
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
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Batal'),
              ),
              ElevatedButton(
                onPressed: () {
                  final value = meaningController.text.trim();

                  if (value.isNotEmpty) {
                    Navigator.pop(
                      dialogContext,
                      value,
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: dialogColors.brandPrimary,
                  foregroundColor: dialogColors.white,
                ),
                child: const Text('Simpan'),
              ),
            ],
          );
        },
      );
    } finally {
      meaningController.dispose();
    }

    if (!mounted || meaning == null || meaning.trim().isEmpty) {
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      await LearningStore.addWord(
        word: text,
        meaning: meaning,
      );

      if (!mounted) return;

      _clearSelection();

      _showMessage(
        'Kosakata disimpan ke Library.',
      );
    } catch (_) {
      _showMessage(
        'Kosakata gagal disimpan.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  // ========================================
  // TEXT TO SPEECH
  // ========================================

  Future<void> _speakSelected() async {
    if (_speaking) {
      await _tts.stop();

      if (mounted) {
        setState(() {
          _speaking = false;
        });
      }

      return;
    }

    final text = _selectedText.trim();

    if (text.isEmpty) return;

    setState(() {
      _speaking = true;
    });

    try {
      await _tts.stop();

      final available = await _tts.isLanguageAvailable(
        'en-US',
      );

      if (available != true) {
        _showMessage(
          'Pelafalan Bahasa Inggris belum tersedia.',
        );

        return;
      }

      await _tts.setLanguage('en-US');

      await _tts.setSpeechRate(
        SettingsStore.notifier.value.ttsSpeechRate,
      );

      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);

      await _tts.awaitSpeakCompletion(true);

      if (!mounted) return;

      await _tts.speak(text);
    } catch (_) {
      _showMessage('Audio gagal diputar.');
    } finally {
      if (mounted) {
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

    _searchResult?.removeListener(
      _onSearchChanged,
    );

    _searchResult?.clear();
    _searchResult = null;

    final value = query.trim();

    if (value.isNotEmpty) {
      _searchResult = _pdfController.searchText(value);

      _searchResult?.addListener(
        _onSearchChanged,
      );
    }

    setState(() {});
  }

  void _clearSearch() {
    _searchResult?.removeListener(
      _onSearchChanged,
    );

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
  // BACK
  // ========================================

  Future<void> _goBack() async {
    await _tts.stop();

    if (!mounted) return;

    if (Navigator.of(context).canPop()) {
      Navigator.pop(context);
    } else {
      openTab(context, 1);
    }
  }

  // ========================================
  // QUIZ
  // ========================================

  Future<void> _openQuiz() async {
    await _tts.stop();

    if (!mounted) return;

    _clearSelection();

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const S09QuizSetup(),
      ),
    );
  }

  // ========================================
  // HEADER BUTTON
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
            child: Icon(
              icon,
              color: colors.ink,
              size: 25,
            ),
          ),
        ),
      ),
    );
  }

  // ========================================
  // HEADER PDF
  // ========================================

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        20,
        14,
        20,
        17,
      ),
      child: Row(
        children: [
          _headerButton(
            icon: Icons.arrow_back_ios_new_rounded,
            tooltip: 'Kembali',
            onTap: _goBack,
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
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 12,
                  ),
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
                Container(
                  height: 25,
                  width: 1,
                  color: colors.border,
                ),
                PopupMenuButton<String>(
                  tooltip: 'Menu PDF',
                  color: colors.surface,
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: colors.ink,
                  ),
                  onSelected: (value) {
                    switch (value) {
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
      padding: const EdgeInsets.fromLTRB(
        20,
        0,
        20,
        14,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 5,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: colors.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.search_rounded,
              color: colors.primary,
            ),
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
                  hintStyle: TextStyle(
                    color: colors.muted,
                    fontSize: 13,
                  ),
                ),
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 13,
                ),
              ),
            ),
            if (result != null && result.hasResult)
              Text(
                '${result.currentInstanceIndex}'
                '/${result.totalInstanceCount}',
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 11,
                ),
              ),
            IconButton(
              tooltip: 'Hasil sebelumnya',
              onPressed: result?.hasResult == true
                  ? () => result!.previousInstance()
                  : null,
              icon: const Icon(
                Icons.keyboard_arrow_up_rounded,
              ),
            ),
            IconButton(
              tooltip: 'Hasil berikutnya',
              onPressed: result?.hasResult == true
                  ? () => result!.nextInstance()
                  : null,
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
              ),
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
            color: Colors.black.withValues(
              alpha: 0.25,
            ),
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
              onTap: _translateSelected,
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
            onPressed: _saving ? null : _saveSelected,
            icon: Icon(
              Icons.bookmark_border_rounded,
              color: colors.white,
              size: 22,
            ),
          ),
          IconButton(
            tooltip: 'Salin teks',
            onPressed: _copySelected,
            icon: Icon(
              Icons.copy_rounded,
              color: colors.white,
              size: 21,
            ),
          ),
          IconButton(
            tooltip: 'Pelafalan',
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
                  : colors.white.withValues(
                      alpha: 0.35,
                    ),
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
                  : colors.white.withValues(
                      alpha: 0.35,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // ========================================
  // PDF EMPTY / ERROR STATE
  // ========================================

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
              style: TextStyle(
                color: colors.muted,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 25),
            ElevatedButton.icon(
              onPressed: _picking ? null : _pickPdf,
              icon: const Icon(
                Icons.folder_open_rounded,
              ),
              label: Text(
                _picking ? 'Membuka...' : 'Pilih file PDF',
              ),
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
    if (_pdfFile == null || _error != null) {
      return _buildEmptyState();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        double toolbarTop = 12;

        final renderObject = _viewerKey.currentContext?.findRenderObject();

        if (_selectedRegion != null &&
            renderObject is RenderBox &&
            renderObject.hasSize) {
          final local = renderObject.globalToLocal(
            _selectedRegion!.topLeft,
          );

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
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                ),
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: 0.09,
                        ),
                        blurRadius: 20,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: SfPdfViewer.file(
                    _pdfFile!,
                    key: ValueKey(_pdfFile!.path),
                    controller: _pdfController,
                    enableTextSelection: true,
                    enableDoubleTapZooming: true,
                    canShowTextSelectionMenu: false,
                    canShowPaginationDialog: false,
                    canShowScrollHead: false,
                    canShowScrollStatus: false,
                    maxZoomLevel: 3.0,
                    pageSpacing: 10,
                    onDocumentLoaded: _onDocumentLoaded,
                    onDocumentLoadFailed: _onDocumentFailed,
                    onTextSelectionChanged: _onTextSelectionChanged,
                    onPageChanged: (details) {
                      if (!mounted) return;

                      setState(() {
                        _page = details.newPageNumber;

                        _selectedText = '';
                        _selectedRegion = null;
                      });
                    },
                    onZoomLevelChanged: (details) {
                      if (!mounted) return;

                      setState(() {
                        _zoom = details.newZoomLevel;
                      });
                    },
                  ),
                ),
              ),
            ),
            if (_loading)
              Positioned.fill(
                child: Container(
                  color: colors.surface,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          color: colors.primary,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Membaca dokumen PDF...',
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_documentReady)
              Positioned(
                right: 27,
                bottom: 18,
                child: _buildZoomControl(),
              ),
            if (_documentReady && _hasSelection)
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
  // PAGINATION ARROW
  // ========================================

  Widget _pageArrow({
    required IconData icon,
    required VoidCallback? onTap,
  }) {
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

  // ========================================
  // PAGE SLIDER
  // ========================================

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
                          _goToPage(
                            value.round(),
                          );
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

  // ========================================
  // TRANSLATE BUTTON
  // ========================================

  Widget _buildTranslateButton() {
    final enabled = _documentReady && _hasSelection;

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
            onTap: enabled ? _translateSelected : null,
            borderRadius: BorderRadius.circular(30),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.translate_rounded,
                    color: enabled ? colors.white : colors.muted,
                    size: 22,
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      'Terjemahkan terpilih',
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

  // ========================================
  // QUIZ BUTTON
  // ========================================

  Widget _buildQuizButton() {
    return Expanded(
      flex: 2,
      child: SizedBox(
        height: 56,
        child: OutlinedButton(
          onPressed: _documentReady ? _openQuiz : null,
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.primary,
            side: BorderSide(
              color: colors.primary.withValues(
                alpha: 0.30,
              ),
              width: 1.4,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.school_outlined,
                size: 23,
              ),
              const SizedBox(width: 7),
              const Flexible(
                child: Text(
                  'Quiz',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ========================================
  // BOTTOM PDF PANEL
  // ========================================

  Widget _buildBottomPanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        20,
        9,
        20,
        16,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(28),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: 0.05,
            ),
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
            Expanded(
              child: _buildPdfViewer(),
            ),
            if (_pdfFile != null && _error == null) _buildBottomPanel(),
          ],
        ),
      ),
      bottomNavigationBar: embedded
          ? null
          : BottomNav(
              currentIndex: 1,
              onChanged: (index) async {
                await _tts.stop();

                // Memeriksa BuildContext yang sama
                // setelah proses asynchronous.

                if (!context.mounted) return;

                openTab(context, index);
              },
            ),
    );
  }
}
