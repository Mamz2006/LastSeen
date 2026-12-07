import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';

import '../nav.dart';
import '../theme/theme_extensions.dart';
import '../services/pdf_history_store.dart';
import 's07_pdf_reader.dart';

// ==========================================
// LASTSEEN - IMPORT PDF
//
// - Khusus dokumen PDF.
// - Tidak menggunakan data dummy.
// - File Picker 13.4.1.
// - Terhubung dengan S07 PDF Reader.
// - Mendukung Light Mode dan Dark Mode.
// - Upload foto tetap berada di Smart Scan.
// - Riwayat PDF tersimpan secara lokal.
// - Terintegrasi dengan PdfHistoryStore.
// - Mendukung pembukaan kembali dokumen.
// - Sinkronisasi riwayat dengan S07.
// ==========================================

class S06ImportDocument extends StatefulWidget {
  const S06ImportDocument({super.key});

  @override
  State<S06ImportDocument> createState() => _S06ImportDocumentState();
}

class _S06ImportDocumentState extends State<S06ImportDocument> {
  // ==========================================
  // WARNA DARI TEMA TERPUSAT
  // ==========================================

  AppThemeColors get colors => context.appColors;

  // ==========================================
  // STATE
  // ==========================================

  bool _busy = false;

  bool _loadingHistory = true;

  bool _historyError = false;

  // Digunakan untuk mencegah hasil pembacaan
  // riwayat lama menimpa hasil yang lebih baru.

  int _historyRequestId = 0;

  // Daftar PDF berasal dari penyimpanan lokal.
  //
  // Tidak lagi menggunakan model _RecentPdf
  // yang hanya tersimpan selama halaman aktif.

  List<PdfHistoryItem> _recentFiles = [];

  // ==========================================
  // STATUS INTERAKSI
  // ==========================================

  bool get _isLocked => _busy || _loadingHistory;

  // ==========================================
  // INISIALISASI HALAMAN
  //
  // Membaca riwayat PDF yang sudah tersimpan
  // ketika halaman Import PDF dibuka.
  //
  // Listener digunakan untuk menerima perubahan
  // riwayat dari halaman lain, termasuk S07.
  // ==========================================

  @override
  void initState() {
    super.initState();

    PdfHistoryStore.changes.addListener(
      _onHistoryChanged,
    );

    _loadHistory();
  }

  // ==========================================
  // DISPOSE
  //
  // Menghapus listener ketika halaman ditutup
  // untuk mencegah memory leak.
  // ==========================================

  @override
  void dispose() {
    PdfHistoryStore.changes.removeListener(
      _onHistoryChanged,
    );

    _historyRequestId++;

    super.dispose();
  }

  // ==========================================
  // LISTENER PERUBAHAN RIWAYAT
  // ==========================================

  void _onHistoryChanged() {
    if (!mounted) return;

    _loadHistory(
      showLoading: false,
    );
  }

  // ==========================================
  // LOAD RIWAYAT PDF
  //
  // Data dibaca dari PdfHistoryStore.
  //
  // Riwayat tetap tersedia meskipun:
  // - Halaman ditutup.
  // - Pengguna berpindah halaman.
  // - Aplikasi ditutup dan dibuka kembali.
  // ==========================================

  Future<void> _loadHistory({
    bool showLoading = true,
  }) async {
    if (!mounted) return;

    final requestId = ++_historyRequestId;

    // Penyimpanan riwayat menggunakan file
    // lokal yang belum didukung pada Web.

    if (kIsWeb) {
      setState(() {
        _recentFiles = [];
        _loadingHistory = false;
        _historyError = false;
      });

      return;
    }

    if (showLoading) {
      setState(() {
        _loadingHistory = true;
        _historyError = false;
      });
    }

    try {
      final history = await PdfHistoryStore.load();

      if (!mounted || requestId != _historyRequestId) {
        return;
      }

      setState(() {
        _recentFiles = history;
        _loadingHistory = false;
        _historyError = false;
      });
    } catch (error) {
      debugPrint(
        'Gagal membaca riwayat PDF: $error',
      );

      if (!mounted || requestId != _historyRequestId) {
        return;
      }

      setState(() {
        _loadingHistory = false;
        _historyError = true;
      });
    }
  }

  // ==========================================
  // NOTIFIKASI
  // ==========================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      );
  }

  // ==========================================
  // IMPORT PDF
  //
  // Menggunakan File Picker versi 13.4.1.
  // Tidak menggunakan FilePicker.platform.
  //
  // Pengguna hanya dapat memilih dokumen PDF.
  //
  // Dokumen disimpan ke penyimpanan internal
  // melalui PdfHistoryStore sebelum dibuka.
  // ==========================================

  Future<void> _importPdf() async {
    if (_isLocked) return;

    // ======================================
    // PEMERIKSAAN PLATFORM
    //
    // S07 versi sekarang membaca file
    // berdasarkan path lokal.
    //
    // Flutter Web membutuhkan integrasi bytes
    // pada PDF Reader.
    // ======================================

    if (kIsWeb) {
      _showMessage(
        'Pembacaan PDF melalui browser '
        'belum tersedia. Gunakan aplikasi '
        'Android untuk membuka dokumen.',
      );

      return;
    }

    setState(() {
      _busy = true;
    });

    try {
      // ======================================
      // PEMILIHAN FILE PDF ASLI
      // ======================================

      final selected = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      // Pengguna membatalkan pemilihan file.

      if (!mounted || selected == null) return;

      // ======================================
      // VALIDASI FORMAT
      // ======================================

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
        _showMessage(
          'Lokasi dokumen PDF tidak dapat dibaca.',
        );

        return;
      }

      // ======================================
      // VALIDASI FILE
      //
      // Pemeriksaan file dilakukan oleh
      // PdfHistoryStore:
      //
      // - File tersedia.
      // - File tidak kosong.
      // - Header PDF valid.
      // - Nama dokumen valid.
      // ======================================

      // ======================================
      // DATA DOKUMEN ASLI
      //
      // PdfHistoryStore membuat salinan PDF
      // ke penyimpanan internal aplikasi.
      //
      // Dokumen asli pengguna tidak diubah.
      // ======================================

      final document = await PdfHistoryStore.savePdf(
        sourcePath: path,
        fileName: name,
      );

      if (!mounted) return;

      // ======================================
      // SIMPAN KE DAFTAR FILE TERAKHIR
      //
      // Metadata sudah disimpan oleh service.
      // Daftar riwayat dimuat kembali agar
      // menampilkan data yang paling baru.
      // ======================================

      await _loadHistory(
        showLoading: false,
      );

      if (!mounted) return;

      // ======================================
      // MENUJU PDF READER
      // ======================================

      await _openPdfReader(document);
    } on FormatException catch (error) {
      _showMessage(
        error.message,
      );
    } on ArgumentError catch (error) {
      _showMessage(
        error.message?.toString() ?? 'Dokumen PDF tidak valid.',
      );
    } on StateError catch (error) {
      _showMessage(
        error.message,
      );
    } catch (error) {
      debugPrint(
        'Gagal mengimpor dokumen PDF: $error',
      );

      _showMessage(
        'Gagal membuka dokumen PDF. '
        'Silakan coba kembali.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  // ==========================================
  // BUKA PDF READER
  //
  // Menggunakan path salinan dokumen yang
  // tersimpan di penyimpanan internal.
  //
  // Setelah kembali dari PDF Reader, daftar
  // dokumen diperbarui kembali.
  // ==========================================

  Future<void> _openPdfReader(
    PdfHistoryItem document,
  ) async {
    if (!mounted) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => S07PdfReader(
          filePath: document.path,
          fileName: document.name,
        ),
      ),
    );

    if (!mounted) return;

    await _loadHistory(
      showLoading: false,
    );
  }

  // ==========================================
  // BUKA KEMBALI FILE TERAKHIR
  //
  // PdfHistoryStore memeriksa ketersediaan PDF,
  // memperbarui waktu terakhir dibuka, dan
  // memindahkan dokumen ke posisi teratas.
  // ==========================================

  Future<void> _openRecentPdf(
    PdfHistoryItem document,
  ) async {
    if (_isLocked) return;

    setState(() {
      _busy = true;
    });

    try {
      final updatedDocument = await PdfHistoryStore.openPdf(
        document.id,
      );

      if (!mounted) return;

      // File mungkin sudah dihapus atau
      // tidak tersedia di penyimpanan aplikasi.

      if (updatedDocument == null) {
        await _loadHistory(
          showLoading: false,
        );

        if (!mounted) return;

        _showMessage(
          'File sudah tidak tersedia. '
          'Silakan pilih kembali dokumen PDF.',
        );

        return;
      }

      await _loadHistory(
        showLoading: false,
      );

      if (!mounted) return;

      await _openPdfReader(
        updatedDocument,
      );
    } on FormatException catch (error) {
      _showMessage(
        error.message,
      );
    } on StateError catch (error) {
      _showMessage(
        error.message,
      );
    } catch (error) {
      debugPrint(
        'Gagal membuka kembali dokumen PDF: $error',
      );

      _showMessage(
        'Dokumen PDF tidak dapat dibuka kembali.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  // ==========================================
  // FORMAT UKURAN FILE
  //
  // Format ukuran file menggunakan getter
  // formattedSize dari PdfHistoryItem.
  //
  // Tidak diperlukan lagi method format
  // ukuran file terpisah pada halaman S06.
  // ==========================================

  // ==========================================
  // TOMBOL KEMBALI
  // ==========================================

  void _goBack() {
    if (_busy) return;

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      openTab(context, 1);
    }
  }

  // ==========================================
  // HALAMAN UTAMA
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final embedded = MainTabShell.isEmbedded(context);

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: colors.background,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 500,
                    ),
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        24,
                        26,
                        24,
                        28,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ==========================
                          // HEADER
                          // ==========================

                          _buildHeader(),

                          const SizedBox(height: 28),

                          // ==========================
                          // AREA UPLOAD UTAMA
                          // ==========================

                          _buildUploadArea(),

                          // ==========================
                          // LOADING
                          // ==========================

                          if (_busy) ...[
                            const SizedBox(height: 16),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: LinearProgressIndicator(
                                color: colors.primary,
                                backgroundColor: colors.selected,
                                minHeight: 5,
                              ),
                            ),
                          ],

                          const SizedBox(height: 24),

                          // ==========================
                          // INFORMASI PDF
                          // ==========================

                          _buildTip(),

                          const SizedBox(height: 32),

                          // ==========================
                          // JUDUL FILE TERAKHIR
                          // ==========================

                          Text(
                            'File terakhir',
                            style: TextStyle(
                              color: colors.ink,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),

                          const SizedBox(height: 12),

                          // ==========================
                          // DAFTAR FILE PDF ASLI
                          // ==========================

                          _buildRecentFiles(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // ==============================
              // NAVIGASI BAWAH
              // ==============================

              if (!embedded) _buildBottomNavigation(),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // HEADER IMPORT PDF
  // ==========================================

  Widget _buildHeader() {
    return Row(
      children: [
        Material(
          color: colors.surface,
          shape: CircleBorder(
            side: BorderSide(
              color: colors.border,
              width: 1.5,
            ),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: _busy ? null : _goBack,
            child: SizedBox(
              height: 48,
              width: 48,
              child: Icon(
                Icons.arrow_back_rounded,
                color: colors.ink,
                size: 22,
              ),
            ),
          ),
        ),
        const SizedBox(width: 15),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Import PDF',
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Baca dan terjemahkan dokumen',
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // AREA UPLOAD UTAMA
  //
  // Ketuk area upload untuk langsung
  // membuka File Picker khusus PDF.
  //
  // Tidak menggunakan bottom sheet
  // pemilihan jenis dokumen.
  // ==========================================

  Widget _buildUploadArea() {
    return Semantics(
      button: true,
      enabled: !_isLocked,
      label: 'Pilih dokumen PDF dari perangkat',
      child: Material(
        color: colors.selected,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          onTap: _isLocked ? null : _importPdf,
          borderRadius: BorderRadius.circular(30),
          child: CustomPaint(
            foregroundPainter: _DashedBorderPainter(
              color: colors.primary.withValues(
                alpha: 0.55,
              ),
            ),
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 28,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // ==========================
                    // IKON UPLOAD PDF
                    // ==========================

                    Container(
                      width: 75,
                      height: 75,
                      decoration: BoxDecoration(
                        color: colors.brandPrimary,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Center(
                        child: _busy
                            ? SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  color: colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : Icon(
                                Icons.upload_file_rounded,
                                color: colors.white,
                                size: 34,
                              ),
                      ),
                    ),

                    const SizedBox(height: 21),

                    // ==========================
                    // JUDUL
                    // ==========================

                    Text(
                      _busy ? 'Membuka dokumen...' : 'Pilih dokumen PDF',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.ink,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),

                    const SizedBox(height: 7),

                    // ==========================
                    // FORMAT FILE
                    // ==========================

                    Text(
                      'Format yang didukung: .pdf',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 14,
                      ),
                    ),

                    const SizedBox(height: 18),

                    // ==========================
                    // INDIKATOR AKSI UPLOAD
                    // ==========================

                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        gradient: _isLocked ? null : colors.primaryGradient,
                        color: _isLocked ? colors.disabled : null,
                        borderRadius: BorderRadius.circular(25),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.folder_open_rounded,
                            color: colors.white,
                            size: 19,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Pilih file PDF',
                            style: TextStyle(
                              color: colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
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
  // INFORMASI PDF
  //
  // Tidak mengklaim OCR PDF sudah aktif.
  // ==========================================

  Widget _buildTip() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: colors.selected,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: colors.primary,
            size: 22,
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tips memilih dokumen',
                  style: TextStyle(
                    color: colors.primary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'Gunakan PDF yang memiliki teks '
                  'yang dapat diseleksi untuk '
                  'menggunakan fitur pemilihan teks.',
                  style: TextStyle(
                    color: colors.ink,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'PDF hasil scan dapat dibaca, '
                  'tetapi pemilihan teks memerlukan '
                  'OCR yang belum tersedia.',
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 12,
                    height: 1.5,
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
  // FILE TERAKHIR
  //
  // Menampilkan dokumen yang benar-benar
  // dipilih oleh pengguna.
  //
  // Data berasal dari penyimpanan lokal
  // PdfHistoryStore.
  // ==========================================

  Widget _buildRecentFiles() {
    // ======================================
    // LOADING RIWAYAT
    // ======================================

    if (_loadingHistory) {
      return _buildHistoryLoading();
    }

    // ======================================
    // ERROR RIWAYAT
    // ======================================

    if (_historyError) {
      return _buildHistoryError();
    }

    // ======================================
    // RIWAYAT KOSONG
    // ======================================

    if (_recentFiles.isEmpty) {
      return _buildEmptyRecentFiles();
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(
          color: colors.border,
          width: 1.3,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          for (int index = 0; index < _recentFiles.length; index++) ...[
            _recentFile(
              document: _recentFiles[index],
            ),
            if (index < _recentFiles.length - 1)
              Divider(
                height: 1,
                color: colors.border,
              ),
          ],
        ],
      ),
    );
  }

  // ==========================================
  // LOADING STATE FILE TERAKHIR
  //
  // Ditampilkan ketika aplikasi membaca
  // riwayat PDF dari penyimpanan lokal.
  // ==========================================

  Widget _buildHistoryLoading() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 22,
        vertical: 26,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(
          color: colors.border,
          width: 1.3,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              color: colors.primary,
              strokeWidth: 2.5,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Memuat dokumen...',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Membaca riwayat PDF dari '
            'penyimpanan perangkat.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ERROR STATE FILE TERAKHIR
  //
  // Memberikan informasi apabila riwayat
  // PDF gagal dibaca.
  //
  // Pengguna dapat mencoba kembali tanpa
  // perlu menutup aplikasi.
  // ==========================================

  Widget _buildHistoryError() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 22,
        vertical: 26,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(
          color: colors.border,
          width: 1.3,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.errorBackground,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(
              Icons.error_outline_rounded,
              color: colors.error,
              size: 29,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Riwayat gagal dimuat',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Riwayat dokumen PDF tidak dapat '
            'dibaca. Silakan coba kembali.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _busy
                ? null
                : () {
                    _loadHistory();
                  },
            icon: Icon(
              Icons.refresh_rounded,
              color: colors.primary,
              size: 19,
            ),
            label: Text(
              'Coba kembali',
              style: TextStyle(
                color: colors.primary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // EMPTY STATE FILE TERAKHIR
  // ==========================================

  Widget _buildEmptyRecentFiles() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 22,
        vertical: 26,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(
          color: colors.border,
          width: 1.3,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.selected,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(
              Icons.folder_open_rounded,
              color: colors.primary,
              size: 29,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Belum ada dokumen',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Dokumen PDF yang kamu pilih '
            'akan muncul di sini.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ITEM FILE TERAKHIR
  //
  // Menggunakan model PdfHistoryItem dari
  // PdfHistoryStore.
  // ==========================================

  Widget _recentFile({
    required PdfHistoryItem document,
  }) {
    return Material(
      color: colors.transparent,
      child: InkWell(
        onTap: _isLocked ? null : () => _openRecentPdf(document),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: 16,
          ),
          child: Row(
            children: [
              // ==============================
              // IKON PDF
              // ==============================

              Container(
                width: 45,
                height: 45,
                decoration: BoxDecoration(
                  color: colors.errorBackground,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.picture_as_pdf_outlined,
                  color: colors.error,
                  size: 24,
                ),
              ),

              const SizedBox(width: 15),

              // ==============================
              // INFORMASI FILE
              // ==============================

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      document.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'PDF · ${document.formattedSize}',
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              Icon(
                Icons.chevron_right_rounded,
                color: colors.muted,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // NAVIGASI BAWAH
  //
  // Desain navigasi asli dipertahankan.
  // ==========================================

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
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(
            color: colors.border,
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(
        12,
        8,
        12,
        8,
      ),
      child: Row(
        children: List.generate(
          labels.length,
          (index) {
            final selected = index == 1;

            return Expanded(
              child: InkWell(
                onTap: _busy ? null : () => openTab(context, index),
                borderRadius: BorderRadius.circular(15),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ==========================
                    // IKON NAVIGASI
                    // ==========================

                    Container(
                      width: 49,
                      height: 35,
                      decoration: BoxDecoration(
                        color: selected ? colors.selected : colors.transparent,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Icon(
                        icons[index],
                        color: selected ? colors.primary : colors.inactive,
                        size: 22,
                      ),
                    ),

                    const SizedBox(height: 5),

                    // ==========================
                    // LABEL NAVIGASI
                    // ==========================

                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        labels[index],
                        style: TextStyle(
                          color: selected ? colors.primary : colors.muted,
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
          },
        ),
      ),
    );
  }
}

// ==========================================
// MODEL FILE PDF TERAKHIR
//
// Model _RecentPdf tidak lagi digunakan.
//
// Data dokumen sekarang menggunakan
// PdfHistoryItem dari PdfHistoryStore.
//
// Seluruh metadata dokumen tersimpan secara
// lokal melalui service tersebut.
// ==========================================

// ==========================================
// BORDER PUTUS-PUTUS AREA UPLOAD
// ==========================================

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({
    required this.color,
  });

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;

    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            1,
            1,
            size.width - 2,
            size.height - 2,
          ),
          const Radius.circular(29),
        ),
      );

    for (final metric in outline.computeMetrics()) {
      double distance = 0;

      while (distance < metric.length) {
        final end = distance + 6 < metric.length ? distance + 6 : metric.length;

        canvas.drawPath(
          metric.extractPath(distance, end),
          paint,
        );

        distance += 11;
      }
    }
  }

  @override
  bool shouldRepaint(
    covariant _DashedBorderPainter oldDelegate,
  ) {
    return oldDelegate.color != color;
  }
}
