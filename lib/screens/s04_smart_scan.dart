import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../nav.dart';
import '../services/ocr_pdf_service.dart';
import '../services/settings_store.dart';
import '../services/translation_service.dart';
import '../theme/theme_extensions.dart';
import 's04b_camera_capture.dart';
import 's05_ocr_review.dart';
import 's06_import_document.dart';

// ==========================================
// LASTSEEN - SMART SCAN REAL-TIME AR
// LIVE AR OVERLAY + MINI ZOOM + FLASH + OCR
// (YOLOv8n + TrOCR-small + MarianMT via Flask)
// ==========================================

class S04SmartScan extends StatefulWidget {
  const S04SmartScan({super.key});

  @override
  State<S04SmartScan> createState() => _S04SmartScanState();
}

class _S04SmartScanState extends State<S04SmartScan>
    with WidgetsBindingObserver {
  // ========================================
  // WARNA
  // ========================================

  AppThemeColors get colors => context.appColors;

  static const Color navy = Color(0xFF15192D);
  static const Color glassColor = Color(0xFF454B61);

  // ========================================
  // CAMERA
  // ========================================

  CameraController? _camera;

  Future<void>? _starting;
  Future<void>? _stopping;

  int _cameraVersion = 0;

  bool _tabVisible = false;
  bool _appVisible = true;
  bool _suspended = false;
  bool _busy = false;
  bool _disposing = false;

  String? _error;

  final ImagePicker _imagePicker = ImagePicker();

  // ========================================
  // REAL-TIME AR OVERLAY STATE
  // ========================================

  bool _arEnabled = true;
  bool _arStreaming = false;
  bool _arProcessing = false;
  int _arGeneration = 0;
  int _arEmptyStreak = 0;
  DateTime _lastArSentAt = DateTime.fromMillisecondsSinceEpoch(0);

  List<OcrBlock> _arBlocks = const [];
  int _arImageWidth = 0;
  int _arImageHeight = 0;
  String _arFullText = '';
  final List<_ArTextTrack> _arTracks = [];

  // Cache sesi AR, bukan penyimpanan permanen. Hasil server tidak dimodifikasi.
  final Map<String, String> _arTranslationCache = {};
  String? _arCacheServer;
  static const int _arCacheLimit = 256;
  static const int _arCoordinateScale = 1000;
  static const bool _arTraceEnabled = bool.fromEnvironment('LASTSEEN_AR_TRACE');

  static const Duration _arInterval = Duration(milliseconds: 700);

  // ========================================
  // FLASH / TORCH
  // ========================================

  bool _flashOn = false;
  bool _changingFlash = false;

  Future<void>? _flashOperation;

  // ========================================
  // BATAS AREA SCAN
  // ========================================

  final GlobalKey _previewKey = GlobalKey();
  final GlobalKey _scanFrameKey = GlobalKey();

  static const double _frameHorizontal = 34.0;
  static const double _frameTop = 0.23;
  static const double _frameBottom = 0.22;

  // ROI disimpan relatif terhadap area kerja kamera.
  Rect? _focusRegion;
  bool _adjustingFocus = false;
  bool _showFocusHint = true;
  int _focusRevision = 0;

  void _invalidateFocus() {
    _focusRevision++;
    _arTracks.clear();
    _arBlocks = const [];
    _arFullText = '';
    _arEmptyStreak = 0;
  }

  void _dismissFocusHint() {
    if (!mounted || _disposing || !_showFocusHint) return;
    setState(() => _showFocusHint = false);
  }

  void _beginFocusGesture() {
    if (_busy || _suspended || _disposing) return;
    setState(() {
      _adjustingFocus = true;
      _showFocusHint = false;
      _invalidateFocus();
    });
  }

  void _endFocusGesture() {
    if (!mounted || _disposing || !_adjustingFocus) return;
    setState(() {
      _adjustingFocus = false;
      _lastArSentAt = DateTime.now();
    });
  }

  void _updateFocus(Rect current, Rect area, Offset delta, int dx, int dy) {
    if (!_adjustingFocus || _busy || _suspended) return;
    final minW = math.min(100.0, current.width);
    final minH = math.min(52.0, current.height);
    double l = current.left;
    double r = current.right;
    double t = current.top;
    double b = current.bottom;
    if (dx == 0 && dy == 0) {
      l = (l + delta.dx)
          .clamp(area.left, area.right - current.width)
          .toDouble();
      t = (t + delta.dy)
          .clamp(area.top, area.bottom - current.height)
          .toDouble();
      r = l + current.width;
      b = t + current.height;
    } else {
      if (dx < 0) l = (l + delta.dx).clamp(area.left, r - minW).toDouble();
      if (dx > 0) r = (r + delta.dx).clamp(l + minW, area.right).toDouble();
      if (dy < 0) t = (t + delta.dy).clamp(area.top, b - minH).toDouble();
      if (dy > 0) b = (b + delta.dy).clamp(t + minH, area.bottom).toDouble();
    }
    setState(() {
      _focusRegion = Rect.fromLTRB(
        (l - area.left) / area.width,
        (t - area.top) / area.height,
        (r - area.left) / area.width,
        (b - area.top) / area.height,
      );
    });
  }

  // ========================================
  // BAHASA
  // ========================================

  String _sourceLanguage = 'English';
  String _targetLanguage = 'Indonesia';
  late bool _defaultDirection;
  bool _languageChosen = false;

  // ========================================
  // MINI ZOOM GLASS
  // ========================================

  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _zoom = 1.0;

  bool _zoomPanelOpen = false;
  bool _zoomDragging = false;
  bool _zoomLoading = false;

  String? _zoomError;

  Timer? _zoomHideTimer;

  final Set<Future<void>> _zoomOperations = {};

  // ========================================
  // KONDISI KAMERA
  // ========================================

  bool get _shouldRun =>
      mounted &&
      !_disposing &&
      !kIsWeb &&
      _tabVisible &&
      _appVisible &&
      !_suspended;

  bool get _cameraReady =>
      _shouldRun && _camera != null && _camera!.value.isInitialized;

  bool get _zoomAvailable => _cameraReady && _maxZoom > _minZoom;

  bool get _flashAvailable =>
      _cameraReady && !_busy && !_suspended && !_changingFlash && !_disposing;

  // ========================================
  // LIFECYCLE
  // ========================================

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    _defaultDirection = SettingsStore.notifier.value.defaultEnglishToIndonesian;
    _applyDefaultDirection(_defaultDirection);
    SettingsStore.notifier.addListener(_onSettingsChanged);
    unawaited(_loadSettings());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final visible = TickerMode.valuesOf(context).enabled;

    if (_tabVisible != visible) {
      _tabVisible = visible;
      if (visible && !_suspended && !_busy) {
        _languageChosen = false;
        _applyDefaultDirection(_defaultDirection);
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _syncCamera();
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appVisible = state == AppLifecycleState.resumed;

    _syncCamera();
  }

  // ========================================
  // MENGATUR CAMERA LIFECYCLE
  // ========================================

  void _syncCamera() {
    if (!mounted || _disposing || kIsWeb) {
      return;
    }

    if (!_shouldRun) {
      if (_camera != null || _starting != null) {
        unawaited(_stopCamera());
      }

      return;
    }

    if (_camera != null || _starting != null || _stopping != null) {
      return;
    }

    final version = ++_cameraVersion;

    final task = _initializeCamera(version);

    _starting = task;

    unawaited(
      task.whenComplete(() {
        if (identical(_starting, task)) {
          _starting = null;
        }
      }),
    );
  }

  bool _isCurrent(int version) {
    return _shouldRun && _cameraVersion == version;
  }

  // ========================================
  // MEMBUKA KAMERA REAL-TIME
  // ========================================

  Future<void> _initializeCamera(int version) async {
    CameraController? candidate;

    try {
      final cameras = await availableCameras();

      if (!_isCurrent(version)) {
        return;
      }

      if (cameras.isEmpty) {
        throw StateError('Kamera tidak ditemukan.');
      }

      final rearCamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      candidate = CameraController(
        rearCamera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.yuv420
            : ImageFormatGroup.bgra8888,
      );

      await candidate.initialize();

      if (!_isCurrent(version)) {
        await candidate.dispose();
        return;
      }

      try {
        await candidate.setFlashMode(FlashMode.off);
      } catch (_) {}

      if (!_isCurrent(version)) {
        await candidate.dispose();
        return;
      }

      setState(() {
        _camera = candidate;
        _error = null;

        _minZoom = 1.0;
        _maxZoom = 1.0;
        _zoom = 1.0;

        _zoomLoading = false;
        _zoomError = null;

        _flashOn = false;
        _changingFlash = false;
      });

      unawaited(_readZoomLimits());

      // Mulai live AR overlay otomatis saat preview siap
      if (_arEnabled && !_busy && !_suspended) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && identical(_camera, candidate)) {
            unawaited(_startArStream());
          }
        });
      }
    } on CameraException catch (e) {
      if (candidate != null && !identical(candidate, _camera)) {
        try {
          await candidate.dispose();
        } catch (_) {}
      }

      if (_isCurrent(version)) {
        setState(() {
          _error = e.description ?? 'Kamera gagal dibuka.';
        });
      }
    } catch (_) {
      if (candidate != null && !identical(candidate, _camera)) {
        try {
          await candidate.dispose();
        } catch (_) {}
      }

      if (_isCurrent(version)) {
        setState(() {
          _error = 'Kamera tidak dapat dibuka. Periksa izin kamera.';
        });
      }
    }
  }

  // ========================================
  // REAL-TIME AR STREAM CONTROL
  // ========================================

  void _toggleArLive() {
    if (_busy || _suspended) return;

    final next = !_arEnabled;
    setState(() {
      _arEnabled = next;
      if (!next) {
        _invalidateFocus();
        // AR Off/On juga menjadi cara meminta hasil baru bila cache salah.
        _arTranslationCache.clear();
      }
    });

    if (next) {
      unawaited(_startArStream());
    } else if (_camera != null) {
      unawaited(_stopArStream(_camera!));
    }
  }

  Future<void> _startArStream() async {
    final controller = _camera;
    if (controller == null ||
        !_cameraReady ||
        !_arEnabled ||
        _arStreaming ||
        _busy ||
        _suspended ||
        _disposing) {
      return;
    }

    final generation = ++_arGeneration;

    try {
      if (controller.value.isStreamingImages) {
        _arStreaming = true;
        return;
      }

      await controller.startImageStream((CameraImage image) {
        _onCameraFrame(image, controller, generation);
      });

      if (mounted &&
          identical(_camera, controller) &&
          generation == _arGeneration) {
        setState(() {
          _arStreaming = true;
        });
      }
    } catch (e) {
      debugPrint('Gagal memulai stream AR: $e');
    }
  }

  Future<void> _stopArStream(CameraController controller) async {
    _arGeneration++;
    _arProcessing = false;
    _invalidateFocus();

    if (mounted && !_disposing && _arStreaming) {
      setState(() {
        _arStreaming = false;
      });
    } else {
      _arStreaming = false;
    }

    try {
      if (controller.value.isInitialized &&
          controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (e) {
      debugPrint('Gagal menghentikan stream AR: $e');
    }
  }

  void _onCameraFrame(
    CameraImage image,
    CameraController controller,
    int generation,
  ) {
    if (!_arEnabled ||
        _adjustingFocus ||
        _zoomDragging ||
        _zoomOperations.isNotEmpty ||
        _arProcessing ||
        _busy ||
        _suspended ||
        _disposing ||
        !mounted ||
        generation != _arGeneration ||
        !identical(_camera, controller)) {
      return;
    }

    final now = DateTime.now();
    if (now.difference(_lastArSentAt) < _arInterval) {
      return;
    }

    final previewObject = _previewKey.currentContext?.findRenderObject();
    final previewSize = controller.value.previewSize;
    final frame = _getScanFrame();

    if (previewObject is! RenderBox ||
        !previewObject.hasSize ||
        previewSize == null ||
        frame == null) {
      return;
    }

    final viewport = previewObject.size;
    final preview = Size(previewSize.height, previewSize.width);
    if (viewport.isEmpty || preview.isEmpty) return;

    final scale = math.max(
      viewport.width / preview.width,
      viewport.height / preview.height,
    );
    final renderedWidth = preview.width * scale;
    final renderedHeight = preview.height * scale;
    final offsetX = (renderedWidth - viewport.width) / 2;
    final offsetY = (renderedHeight - viewport.height) / 2;

    final normLeft = ((frame.left + offsetX) / renderedWidth)
        .clamp(0.0, 1.0)
        .toDouble();
    final normRight = ((frame.right + offsetX) / renderedWidth)
        .clamp(0.0, 1.0)
        .toDouble();
    final normTop = ((frame.top + offsetY) / renderedHeight)
        .clamp(0.0, 1.0)
        .toDouble();
    final normBottom = ((frame.bottom + offsetY) / renderedHeight)
        .clamp(0.0, 1.0)
        .toDouble();

    if (normRight <= normLeft || normBottom <= normTop) return;

    final planes = image.planes;
    if (planes.isEmpty) return;

    final isBgra = image.format.group == ImageFormatGroup.bgra8888;
    if (!isBgra && planes.length < 3) return;

    _arProcessing = true;
    _lastArSentAt = now;

    final payload = _ArFramePayload(
      width: image.width,
      height: image.height,
      isBgra: isBgra,
      sensorOrientation: controller.description.sensorOrientation,
      mirrored:
          controller.description.lensDirection == CameraLensDirection.front,
      normLeft: normLeft,
      normTop: normTop,
      normRight: normRight,
      normBottom: normBottom,
      yBytes: Uint8List.fromList(planes[0].bytes),
      yRowStride: planes[0].bytesPerRow,
      uBytes: isBgra ? Uint8List(0) : Uint8List.fromList(planes[1].bytes),
      vBytes: isBgra ? Uint8List(0) : Uint8List.fromList(planes[2].bytes),
      uRowStride: isBgra ? 0 : planes[1].bytesPerRow,
      uPixelStride: isBgra ? 4 : (planes[1].bytesPerPixel ?? 1),
      vRowStride: isBgra ? 0 : planes[2].bytesPerRow,
      vPixelStride: isBgra ? 4 : (planes[2].bytesPerPixel ?? 1),
    );

    unawaited(_processArFrame(payload, generation, _focusRevision));
  }

  bool _isArFrameCurrent(int generation, int focusRevision) =>
      mounted &&
      !_disposing &&
      _arEnabled &&
      !_busy &&
      !_suspended &&
      !_adjustingFocus &&
      !_zoomDragging &&
      _zoomOperations.isEmpty &&
      generation == _arGeneration &&
      focusRevision == _focusRevision;

  Future<void> _processArFrame(
    _ArFramePayload payload,
    int generation,
    int focusRevision,
  ) async {
    try {
      final jpegBytes = await compute(_encodeArFrameCrop, payload);
      if (!_isArFrameCurrent(generation, focusRevision) ||
          jpegBytes == null ||
          jpegBytes.isEmpty) {
        return;
      }

      final server = TranslationService.baseUrl;
      if (_arCacheServer != server) {
        _arCacheServer = server;
        _arTranslationCache.clear();
      }

      // OCR saja. MarianMT dipanggil terpisah hanya untuk teks stabil baru.
      final result = await OcrPdfService.scanImageBytes(
        jpegBytes,
        filename: 'ar_frame.jpg',
        sourceLang: 'en',
        targetLang: 'id',
        translate: false,
        mode: 'realtime',
      );

      if (!_isArFrameCurrent(generation, focusRevision) ||
          server != TranslationService.baseUrl)
        return;

      if (result.imageWidth <= 0 || result.imageHeight <= 0) {
        _recordArMiss();
        return;
      }

      // Koordinat dinormalisasi agar perubahan dimensi respons tidak
      // membuat semua track dianggap sebagai objek baru.
      final validBlocks = <OcrBlock>[];
      for (final block in result.blocks) {
        final box = block.bbox;
        if (block.text.trim().isEmpty ||
            !box.left.isFinite ||
            !box.top.isFinite ||
            !box.width.isFinite ||
            !box.height.isFinite ||
            box.width <= 0 ||
            box.height <= 0)
          continue;
        final rect = Rect.fromLTWH(
          box.left * _arCoordinateScale / result.imageWidth,
          box.top * _arCoordinateScale / result.imageHeight,
          box.width * _arCoordinateScale / result.imageWidth,
          box.height * _arCoordinateScale / result.imageHeight,
        ).intersect(const Rect.fromLTWH(0, 0, 1000, 1000));
        if (!rect.isFinite || rect.isEmpty) continue;
        validBlocks.add(
          OcrBlock(
            text: block.text,
            translation: '',
            confidence: block.confidence,
            bbox: OcrBbox(
              left: rect.left,
              top: rect.top,
              width: rect.width,
              height: rect.height,
            ),
          ),
        );
      }

      setState(() {
        _arImageWidth = _arCoordinateScale;
        _arImageHeight = _arCoordinateScale;
        _arEmptyStreak = validBlocks.isEmpty ? _arEmptyStreak + 1 : 0;
        _updateArTracks(validBlocks);
        _publishArTracks();
      });

      // Semua blok stabil tetap tersedia di panel; hanya label yang dibatasi.
      final missing = <String, String>{};
      for (final track in _arTracks) {
        final block = track.displayBlock;
        if (block == null || track.misses != 0) continue;
        final key = _arCacheKey(block.text);
        if (key.isNotEmpty && !_arTranslationCache.containsKey(key)) {
          missing[key] = block.text.trim();
        }
      }
      if (missing.isEmpty) {
        if (kDebugMode && _arTraceEnabled) {
          debugPrint(
            '[AR_STABLE] no translation request; '
            'stable=${_arBlocks.length} cache=${_arTranslationCache.length}',
          );
        }
        return;
      }

      // Kegagalan penerjemahan tidak membuang track OCR yang sudah stabil.
      try {
        final keys = missing.keys.toList(growable: false);
        if (kDebugMode && _arTraceEnabled) {
          debugPrint('[AR_STABLE] translate batch: ${keys.length} new text(s)');
        }
        final translated = await TranslationService.translateBatch(
          missing.values.toList(growable: false),
          sourceLang: 'en',
          targetLang: 'id',
        );
        if (!_isArFrameCurrent(generation, focusRevision) ||
            server != TranslationService.baseUrl)
          return;
        if (translated.length != keys.length) {
          throw const TranslationException(
            'Jumlah hasil terjemahan AR tidak cocok.',
          );
        }
        setState(() {
          for (var i = 0; i < keys.length; i++) {
            final value = translated[i].trim();
            if (value.isNotEmpty) _arTranslationCache[keys[i]] = value;
          }
          // Jangan evict teks yang sedang dipakai oleh track aktif.
          final activeKeys = _arTracks
              .map((track) => track.displayBlock)
              .whereType<OcrBlock>()
              .map((block) => _arCacheKey(block.text))
              .toSet();
          while (_arTranslationCache.length > _arCacheLimit) {
            final unused = _arTranslationCache.keys.where(
              (key) => !activeKeys.contains(key),
            );
            if (unused.isEmpty) break;
            _arTranslationCache.remove(unused.first);
          }
          _publishArTracks();
        });
      } catch (e) {
        debugPrint('Terjemahan AR belum tersedia: $e');
      }
    } catch (e) {
      debugPrint('AR frame dilewati: $e');
      if (_isArFrameCurrent(generation, focusRevision)) _recordArMiss();
    } finally {
      if (generation == _arGeneration) {
        _arProcessing = false;
        _lastArSentAt = DateTime.now();
      }
    }
  }

  // ========================================
  // ADAPTIVE AR: TRACKING OCR & TRANSLATION CACHE
  // ========================================

  // Case dipertahankan pada cache (misalnya US dan us dapat berbeda arti).
  static String _arCacheKey(String text) =>
      text.trim().replaceAll(RegExp(r'\s+'), ' ');

  void _recordArMiss() {
    setState(() {
      _arEmptyStreak++;
      _updateArTracks(const <OcrBlock>[]);
      _publishArTracks();
    });
  }

  void _publishArTracks() {
    final blocks = <OcrBlock>[];
    for (final track in _arTracks) {
      final block = track.displayBlock;
      if (block == null) continue;
      blocks.add(
        OcrBlock(
          text: block.text,
          translation: _arTranslationCache[_arCacheKey(block.text)] ?? '',
          confidence: block.confidence,
          bbox: block.bbox,
        ),
      );
    }
    blocks.sort((a, b) {
      final top = a.bbox.top.compareTo(b.bbox.top);
      return top != 0 ? top : a.bbox.left.compareTo(b.bbox.left);
    });
    _arBlocks = blocks;
    _arFullText = blocks.map((block) => block.text.trim()).join('\n');
  }

  void _updateArTracks(List<OcrBlock> incoming) {
    final unmatched = incoming.toList();
    final seen = <_ArTextTrack>{};

    // Pass pertama: prioritaskan teks yang sama walau posisi bergeser.
    // Pass kedua: kandidat teks berbeda harus berada di area yang sama.
    for (final sameTextOnly in [true, false]) {
      for (final track in _arTracks) {
        if (seen.contains(track)) continue;
        int bestIndex = -1;
        double bestScore = -1;
        for (var i = 0; i < unmatched.length; i++) {
          final block = unmatched[i];
          final box = _ArTextTrack.rectOf(block);
          final distance = (track.bounds.center - box.center).distance;
          final overlap = track.bounds.intersect(box);
          final intersection = overlap.isEmpty
              ? 0.0
              : overlap.width * overlap.height;
          final union =
              track.bounds.width * track.bounds.height +
              box.width * box.height -
              intersection;
          final iou = union > 0 ? intersection / union : 0.0;
          if (sameTextOnly) {
            if (!track.matchesText(block) || (iou < 0.10 && distance > 180))
              continue;
          } else if (iou < 0.35 || distance > 150) {
            continue;
          }
          final score = iou - distance / 1000;
          if (bestIndex == -1 || score > bestScore) {
            bestIndex = i;
            bestScore = score;
          }
        }
        if (bestIndex >= 0) {
          track.observe(unmatched.removeAt(bestIndex));
          seen.add(track);
        }
      }
    }
    for (final track in _arTracks) {
      if (!seen.contains(track)) track.miss();
    }
    _arTracks.removeWhere((track) => track.misses >= 3);
    for (final block in unmatched) {
      _arTracks.add(_ArTextTrack(block));
    }
    if (_arEmptyStreak >= 3) _arTracks.clear();
  }

  // ========================================
  // MEMBACA BATAS ZOOM KAMERA
  // ========================================

  Future<void> _readZoomLimits() async {
    final controller = _camera;

    if (controller == null ||
        !controller.value.isInitialized ||
        _zoomLoading ||
        _disposing) {
      return;
    }

    setState(() {
      _zoomLoading = true;
      _zoomError = null;
    });

    try {
      final values = await Future.wait<double>([
        controller.getMinZoomLevel(),
        controller.getMaxZoomLevel(),
      ]);

      if (!mounted || _disposing || !identical(_camera, controller)) {
        return;
      }

      final minZoom = values[0];
      final maxZoom = values[1];

      if (!minZoom.isFinite || !maxZoom.isFinite || maxZoom < minZoom) {
        throw StateError('Batas zoom tidak valid.');
      }

      final initialZoom = _zoom.clamp(minZoom, maxZoom).toDouble();

      setState(() {
        _minZoom = minZoom;
        _maxZoom = maxZoom;
        _zoom = initialZoom;

        _zoomLoading = false;

        if (maxZoom <= minZoom) {
          _zoomError = 'Kamera tidak menyediakan rentang zoom.';
        }
      });

      if (_zoomPanelOpen && _zoomAvailable) {
        _scheduleZoomHide();
      }
    } catch (_) {
      if (!mounted || _disposing || !identical(_camera, controller)) {
        return;
      }

      setState(() {
        _zoomLoading = false;
        _zoomError = 'Batas zoom belum berhasil dibaca.';
      });
    }
  }

  // ========================================
  // MENGHENTIKAN & MELEPAS KAMERA
  // ========================================

  Future<void> _stopCamera() async {
    ++_cameraVersion;

    final ongoingStop = _stopping;

    if (ongoingStop != null) {
      await ongoingStop;
      return;
    }

    final task = _releaseCamera();

    _stopping = task;

    try {
      await task;
    } finally {
      if (identical(_stopping, task)) {
        _stopping = null;
      }

      if (_shouldRun) {
        _syncCamera();
      }
    }
  }

  Future<void> _releaseCamera() async {
    _zoomHideTimer?.cancel();

    _zoomPanelOpen = false;
    _zoomDragging = false;
    _adjustingFocus = false;
    _arGeneration++;
    _arProcessing = false;
    _arStreaming = false;
    _invalidateFocus();

    final starting = _starting;

    if (starting != null) {
      try {
        await starting;
      } catch (_) {}
    }

    final controller = _camera;

    _camera = null;

    _zoomLoading = false;
    _zoomError = null;

    _flashOn = false;
    _changingFlash = false;

    if (controller != null && mounted && !_disposing) {
      setState(() {});
      await WidgetsBinding.instance.endOfFrame;
    }

    if (controller != null) {
      await _disposeCameraSafely(controller);
    }
  }

  Future<void> _disposeCameraSafely(CameraController controller) async {
    await _stopArStream(controller);

    final operations = _zoomOperations.toList();
    if (operations.isNotEmpty) {
      try {
        await Future.wait(operations);
      } catch (_) {}
    }

    await _turnOffFlash(controller);

    try {
      await controller.dispose();
    } catch (_) {}
  }

  // ========================================
  // FLASH / TORCH CAMERA
  // ========================================

  Future<void> _toggleFlash() async {
    final controller = _camera;

    if (controller == null || !_flashAvailable) {
      return;
    }

    final nextFlash = !_flashOn;

    setState(() {
      _changingFlash = true;
    });

    Future<void>? operation;

    try {
      operation = controller.setFlashMode(
        nextFlash ? FlashMode.torch : FlashMode.off,
      );

      _flashOperation = operation;

      await operation;

      if (!mounted || _disposing || !identical(_camera, controller)) {
        return;
      }

      setState(() {
        _flashOn = nextFlash;
      });
    } catch (_) {
      if (mounted && !_disposing && identical(_camera, controller)) {
        _showMessage('Flash tidak tersedia pada kamera ini.');
      }
    } finally {
      if (identical(_flashOperation, operation)) {
        _flashOperation = null;
      }

      if (mounted && !_disposing && identical(_camera, controller)) {
        setState(() {
          _changingFlash = false;
        });
      }
    }
  }

  Future<void> _turnOffFlash(CameraController controller) async {
    final operation = _flashOperation;

    if (operation != null) {
      try {
        await operation;
      } catch (_) {}
    }

    try {
      if (controller.value.isInitialized) {
        await controller.setFlashMode(FlashMode.off);
      }
    } catch (_) {}
  }

  // ========================================
  // MINI ZOOM GLASS
  // ========================================

  void _toggleZoomPanel() {
    if (_busy || _suspended) return;

    if (!_cameraReady) {
      _showMessage('Kamera belum siap. Coba lagi setelah preview muncul.');
      return;
    }

    _zoomHideTimer?.cancel();

    setState(() {
      _zoomPanelOpen = !_zoomPanelOpen;
      _zoomDragging = false;
    });

    if (_zoomPanelOpen) {
      if (!_zoomLoading && !_zoomAvailable) {
        unawaited(_readZoomLimits());
      } else if (_zoomAvailable) {
        _scheduleZoomHide();
      }
    }
  }

  void _scheduleZoomHide() {
    _zoomHideTimer?.cancel();

    if (!_zoomPanelOpen || _zoomDragging || _zoomLoading || !_zoomAvailable) {
      return;
    }

    _zoomHideTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted || _disposing || _zoomDragging || !_zoomPanelOpen) {
        return;
      }

      setState(() {
        _zoomPanelOpen = false;
      });
    });
  }

  void _changeZoom(double value) {
    final controller = _camera;

    if (controller == null || !_cameraReady || _busy || !_zoomAvailable) {
      return;
    }

    final next = value.clamp(_minZoom, _maxZoom).toDouble();

    setState(() {
      _zoom = next;
      _invalidateFocus();
    });

    final Future<void> operation = controller
        .setZoomLevel(next)
        .catchError((Object _) {});

    _zoomOperations.add(operation);

    unawaited(
      operation.whenComplete(() {
        _zoomOperations.remove(operation);
      }),
    );
  }

  // ========================================
  // TOMBOL FLASH, AR LIVE, DAN MINI ZOOM
  // ========================================

  Widget _buildMiniFlashButton() {
    final enabled = _flashAvailable;
    final tooltip = _flashOn ? 'Matikan flash' : 'Nyalakan flash';

    return Semantics(
      button: true,
      enabled: enabled,
      toggled: _flashOn,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: ClipOval(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: enabled ? () => unawaited(_toggleFlash()) : null,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: glassColor.withValues(alpha: 0.43),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.28),
                      width: 1,
                    ),
                  ),
                  child: Center(
                    child: _changingFlash
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 1.6,
                            ),
                          )
                        : AnimatedSwitcher(
                            duration: const Duration(milliseconds: 150),
                            child: Icon(
                              _flashOn
                                  ? Icons.flash_on_rounded
                                  : Icons.flash_off_rounded,
                              key: ValueKey(_flashOn),
                              color: enabled ? Colors.white : Colors.white54,
                              size: 19,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildArToggleButton() {
    return Tooltip(
      message: _arEnabled
          ? 'Matikan terjemahan AR real-time'
          : 'Aktifkan terjemahan AR real-time',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _busy || _suspended ? null : _toggleArLive,
              borderRadius: BorderRadius.circular(30),
              child: Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: _arEnabled
                      ? colors.brandPrimary.withValues(alpha: 0.78)
                      : glassColor.withValues(alpha: 0.43),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: Colors.white.withValues(
                      alpha: _arEnabled ? 0.55 : 0.28,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _arEnabled
                            ? const Color(0xFF4ADE80)
                            : Colors.white54,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _arEnabled ? 'AR Live' : 'AR Off',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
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

  Widget _buildMiniZoomButton() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _toggleZoomPanel,
            borderRadius: BorderRadius.circular(30),
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: glassColor.withValues(alpha: 0.43),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.zoom_in_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${_zoom.toStringAsFixed(1)}×',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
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

  Widget _buildZoomSlider() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: glassColor.withValues(alpha: 0.43),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
          ),
          child: Row(
            children: [
              if (_zoomLoading) ...[
                const SizedBox(width: 8),
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Menyiapkan zoom...',
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ] else if (!_zoomAvailable) ...[
                Expanded(
                  child: Text(
                    _zoomError ?? 'Zoom belum tersedia.',
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                    maxLines: 2,
                  ),
                ),
                IconButton(
                  tooltip: 'Coba baca zoom lagi',
                  onPressed: _busy ? null : () => unawaited(_readZoomLimits()),
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
              ] else ...[
                const SizedBox(width: 5),
                SizedBox(
                  width: 48,
                  child: Text(
                    '${_zoom.toStringAsFixed(1)}×',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: colors.brandPrimary,
                      inactiveTrackColor: Colors.white.withValues(alpha: 0.25),
                      thumbColor: colors.brandPrimary,
                      overlayColor: colors.brandPrimary.withValues(alpha: 0.15),
                      trackHeight: 3.5,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 10,
                      ),
                    ),
                    child: Slider(
                      min: _minZoom,
                      max: _maxZoom,
                      value: _zoom.clamp(_minZoom, _maxZoom).toDouble(),
                      onChangeStart: (_) {
                        _zoomHideTimer?.cancel();
                        _zoomDragging = true;
                      },
                      onChanged: _busy ? null : _changeZoom,
                      onChangeEnd: (_) {
                        _zoomDragging = false;
                        _scheduleZoomHide();
                      },
                    ),
                  ),
                ),
              ],
              IconButton(
                tooltip: 'Tutup zoom',
                onPressed: _busy ? null : _toggleZoomPanel,
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 19,
                ),
                constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildZoomControl() {
    return Align(
      alignment: Alignment.centerRight,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        child: _zoomPanelOpen
            ? SizedBox(
                key: const ValueKey('zoomSlider'),
                width: double.infinity,
                child: _buildZoomSlider(),
              )
            : Row(
                key: const ValueKey('arAndZoom'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildArToggleButton(),
                  const SizedBox(width: 8),
                  _buildMiniZoomButton(),
                ],
              ),
      ),
    );
  }

  Widget _buildCameraBottomControls() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildMiniFlashButton(),
        const SizedBox(width: 10),
        Expanded(child: _buildZoomControl()),
      ],
    );
  }

  // ========================================
  // OVERLAY AR TERJEMAHAN DI ATAS KATA INGGRIS
  // ========================================

  Widget _buildArOverlay() {
    if (!_arEnabled ||
        _arBlocks.isEmpty ||
        _arImageWidth <= 0 ||
        _arImageHeight <= 0) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        if (!w.isFinite || !h.isFinite || w < 72 || h < 32) {
          return const SizedBox.shrink();
        }
        final bounds = Rect.fromLTWH(0, 0, w, h);
        final candidates = <({Rect rect, OcrBlock block, double score})>[];
        String normalize(String text) =>
            text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

        // Seleksi tampilan saja: semua hasil asli tetap ada di panel detail.
        for (final block in _arBlocks) {
          final source = normalize(block.text);
          final target = normalize(block.translation);
          if (source.isEmpty ||
              target.isEmpty ||
              source == target ||
              !RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿ]').hasMatch(source)) {
            continue;
          }
          final b = block.bbox;
          if (!b.left.isFinite ||
              !b.top.isFinite ||
              !b.width.isFinite ||
              !b.height.isFinite ||
              b.width <= 0 ||
              b.height <= 0) {
            continue;
          }
          final raw = Rect.fromLTWH(
            b.left * w / _arImageWidth,
            b.top * h / _arImageHeight,
            b.width * w / _arImageWidth,
            b.height * h / _arImageHeight,
          );
          if (!raw.isFinite) continue;
          final rect = raw.intersect(bounds);
          if (rect.isEmpty) continue;
          final distance = (rect.center - bounds.center).distance;
          final score =
              math.sqrt(rect.width * rect.height) /
              (1.0 + distance / math.max(w, h));
          candidates.add((rect: rect, block: block, score: score));
        }
        candidates.sort((a, b) => b.score.compareTo(a.score));

        // Setiap label diputuskan secara independen.
        final labels = <({Rect rect, OcrBlock block, double font})>[];
        final highlights = <({Rect rect, OcrBlock block})>[];
        const maxLabels = 3;
        const maxHighlights = 3;
        for (final item in candidates) {
          if (labels.length >= maxLabels) break;
          final r = item.rect;
          final width = math.min(w, math.max(72.0, r.width + 24));
          final font = (r.height * .55).clamp(12.0, 14.0).toDouble();
          final painter = TextPainter(
            text: TextSpan(
              text: item.block.translation.trim(),
              style: TextStyle(
                fontSize: font,
                fontWeight: FontWeight.w700,
                height: 1.15,
              ),
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 2,
            ellipsis: '…',
          )..layout(maxWidth: width - 14);
          final height = math.max(28.0, painter.height + 8);
          painter.dispose();
          if (height > h) continue;
          final left = (r.center.dx - width / 2)
              .clamp(0.0, w - width)
              .toDouble();
          // Coba posisi asli, di atas, lalu di bawah teks.
          Rect? chosen;
          for (final y in [r.top, r.top - height - 4, r.bottom + 4]) {
            final top = y.clamp(0.0, h - height).toDouble();
            final box = Rect.fromLTWH(left, top, width, height);
            if (!labels.any((other) => other.rect.inflate(4).overlaps(box))) {
              chosen = box;
              break;
            }
          }
          if (chosen != null) {
            labels.add((rect: chosen, block: item.block, font: font));
          }
        }

        // Highlight hanya untuk kandidat yang belum mendapatkan label.
        for (final item in candidates) {
          if (highlights.length >= maxHighlights) break;
          if (labels.any(
                (l) =>
                    identical(l.block, item.block) ||
                    l.rect.inflate(3).overlaps(item.rect),
              ) ||
              highlights.any((l) => l.rect.inflate(3).overlaps(item.rect))) {
            continue;
          }
          highlights.add((rect: item.rect, block: item.block));
        }

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            for (final item in highlights)
              Positioned.fromRect(
                rect: item.rect,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () =>
                      unawaited(_openArReview(preferred: [item.block])),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0x184664F2),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFF93A7FF)),
                    ),
                  ),
                ),
              ),
            for (final label in labels)
              Positioned.fromRect(
                rect: label.rect,
                child: Semantics(
                  button: true,
                  label: 'Lihat hasil terjemahan',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () =>
                        unawaited(_openArReview(preferred: [label.block])),
                    child: Container(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xE81B2347),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF8095FF)),
                      ),
                      child: Text(
                        label.block.translation.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: label.font,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _openArReview({List<OcrBlock>? preferred}) async {
    if (!mounted || _disposing || _busy || _suspended || _arBlocks.isEmpty)
      return;

    // Snapshot agar hasil tidak berubah saat pengguna membaca panel.
    final snapshot = List<OcrBlock>.of(_arBlocks);
    final capturedText = _arFullText.trim().isNotEmpty
        ? _arFullText.trim()
        : snapshot
              .map((b) => b.text.trim())
              .where((t) => t.isNotEmpty)
              .join('\n');
    int compareBlocks(OcrBlock a, OcrBlock b) {
      final top = a.bbox.top.compareTo(b.bbox.top);
      return top != 0 ? top : a.bbox.left.compareTo(b.bbox.left);
    }

    snapshot.sort(compareBlocks);
    final selected = (preferred ?? const <OcrBlock>[]).toSet();
    final ordered = [
      ...snapshot.where(selected.contains),
      ...snapshot.where((b) => !selected.contains(b)),
    ];

    setState(() => _suspended = true);
    try {
      await _stopCamera();
      if (!mounted || _disposing || !_tabVisible || !_appVisible) return;

      final openFullReview = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: colors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (sheetContext) {
          final theme = sheetContext.appColors;
          return SafeArea(
            top: false,
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * .72,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Hasil Terjemahan AR',
                                style: TextStyle(
                                  color: theme.ink,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${ordered.length} blok • English → Indonesia',
                                style: TextStyle(
                                  color: theme.muted,
                                  fontSize: 12,
                                ),
                              ),
                              if (selected.isNotEmpty)
                                Text(
                                  'Area pilihan ditampilkan terlebih dahulu',
                                  style: TextStyle(
                                    color: theme.muted,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Tutup',
                          onPressed: () =>
                              Navigator.of(sheetContext).pop(false),
                          icon: Icon(Icons.close, color: theme.ink),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: theme.border),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: ordered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, index) {
                        final block = ordered[index];
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: theme.background,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: theme.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ENGLISH',
                                style: TextStyle(
                                  color: theme.muted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 5),
                              SelectableText(
                                block.text,
                                style: TextStyle(
                                  color: theme.ink,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'INDONESIA',
                                style: TextStyle(
                                  color: theme.primary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 5),
                              SelectableText(
                                block.translation.trim().isEmpty
                                    ? 'Terjemahan belum tersedia.'
                                    : block.translation,
                                style: TextStyle(
                                  color: theme.ink,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  if (capturedText.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => Navigator.of(sheetContext).pop(true),
                          child: const Text('Buka OCR Review'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
      if (openFullReview == true &&
          mounted &&
          !_disposing &&
          _tabVisible &&
          _appVisible) {
        await _openOcrResult(capturedText, sourceLabel: 'Kamera AR');
      }
    } finally {
      if (mounted && !_disposing) {
        setState(() => _suspended = false);
        _syncCamera();
      }
    }
  }

  // ========================================
  // BAHASA
  // ========================================

  void _applyDefaultDirection(bool englishToIndonesian) {
    _sourceLanguage = englishToIndonesian ? 'English' : 'Indonesia';
    _targetLanguage = englishToIndonesian ? 'Indonesia' : 'English';
  }

  Future<void> _loadSettings() async {
    try {
      await SettingsStore.load();
      if (mounted && !_disposing) _onSettingsChanged();
    } catch (_) {
      _showMessage('Pengaturan belum berhasil dimuat.');
    }
  }

  void _onSettingsChanged() {
    if (!mounted || _disposing) return;
    final direction = SettingsStore.notifier.value.defaultEnglishToIndonesian;
    if (direction == _defaultDirection) return;
    _defaultDirection = direction;
    if (_busy || _suspended) return;
    if (_languageChosen && _tabVisible) return;
    setState(() => _applyDefaultDirection(direction));
  }

  Future<void> _scanHaptic() async {
    if (!SettingsStore.notifier.value.hapticFeedback) return;
    try {
      await HapticFeedback.selectionClick();
    } catch (_) {}
  }

  void _swapLanguage() {
    if (_busy || _suspended) return;

    setState(() {
      _languageChosen = true;
      final previous = _sourceLanguage;
      _sourceLanguage = _targetLanguage;
      _targetLanguage = previous;
    });
  }

  void _setLanguage(String source, String target) {
    if (!mounted || _busy || _suspended) return;

    setState(() {
      _languageChosen = true;
      _sourceLanguage = source;
      _targetLanguage = target;
    });
  }

  void _showLanguagePicker() {
    if (_busy || _suspended) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Pilih bahasa pemindaian',
                  style: TextStyle(
                    color: colors.ink,
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tentukan arah bahasa yang digunakan.',
                  style: TextStyle(color: colors.muted, fontSize: 13),
                ),
                const SizedBox(height: 24),
                _languageOption(
                  title: 'English → Indonesia',
                  selected: _sourceLanguage == 'English',
                  onTap: () {
                    _setLanguage('English', 'Indonesia');
                    Navigator.pop(sheetContext);
                  },
                ),
                const SizedBox(height: 12),
                _languageOption(
                  title: 'Indonesia → English',
                  selected: _sourceLanguage == 'Indonesia',
                  onTap: () {
                    _setLanguage('Indonesia', 'English');
                    Navigator.pop(sheetContext);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _languageOption({
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? colors.selected : colors.background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 17),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? colors.primary : colors.border,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: colors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (selected)
                Icon(Icons.check_circle_rounded, color: colors.primary),
            ],
          ),
        ),
      ),
    );
  }

  // ========================================
  // HEADER SCANNER
  // ========================================

  Widget _glassCircleButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: Container(
                width: 49,
                height: 49,
                decoration: BoxDecoration(
                  color: glassColor.withValues(alpha: 0.43),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                  ),
                ),
                child: Center(
                  child: Icon(
                    icon,
                    color: onTap == null ? Colors.white54 : Colors.white,
                    size: 23,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGlassLanguagePicker() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          height: 49,
          decoration: BoxDecoration(
            color: glassColor.withValues(alpha: 0.43),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _showLanguagePicker,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$_sourceLanguage  →  $_targetLanguage',
                            maxLines: 1,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tukar bahasa',
                onPressed: _busy || _suspended ? null : _swapLanguage,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                icon: const Icon(
                  Icons.swap_horiz_rounded,
                  color: Colors.white,
                  size: 23,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScannerHeader() {
    return Row(
      children: [
        _glassCircleButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: _busy || _suspended ? null : () => openTab(context, 0),
        ),
        const SizedBox(width: 9),
        Expanded(child: _buildGlassLanguagePicker()),
        const SizedBox(width: 9),
        _glassCircleButton(
          icon: Icons.fullscreen_rounded,
          tooltip: 'Kamera fullscreen',
          onTap: _busy || _suspended
              ? null
              : () => unawaited(_openFullCamera()),
        ),
      ],
    );
  }

  void _showMessage(String message) {
    if (!mounted || _disposing) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _openOcrResult(
    String text, {
    String? imagePath,
    String? sourceLabel,
  }) async {
    if (!mounted || _disposing || text.trim().isEmpty) {
      return;
    }

    final route = MaterialPageRoute<void>(
      builder: (_) => S05OcrReview(
        initialText: text,
        imagePath: imagePath,
        englishToIndonesian: true,
        sourceLabel: sourceLabel,
      ),
    );

    await Navigator.of(context).push<void>(route);
    await route.completed;
  }

  Future<void> _openFullCamera() async {
    if (_busy || _suspended) return;

    if (kIsWeb) {
      _showMessage('Kamera fullscreen tersedia di HP Android.');
      return;
    }

    setState(() {
      _suspended = true;
      _error = null;
    });

    try {
      await _stopCamera();

      if (!mounted) return;

      final route = MaterialPageRoute<String>(
        builder: (_) => const S04BCameraCapture(),
      );

      final scannedText = await Navigator.of(context).push<String>(route);
      await route.completed;

      if (!mounted) return;

      if (scannedText != null && scannedText.trim().isNotEmpty) {
        await _openOcrResult(scannedText, sourceLabel: 'Kamera');
      }
    } catch (_) {
      _showMessage('Mode kamera fullscreen gagal dibuka.');
    } finally {
      if (mounted) {
        setState(() {
          _suspended = false;
          _error = null;
        });

        _tabVisible = TickerMode.valuesOf(context).enabled;
        _syncCamera();
      }
    }
  }

  // ========================================
  // KOORDINAT BINGKAI & CROP FOTO
  // ========================================

  Rect? _getScanFrame() {
    final previewContext = _previewKey.currentContext;
    final frameContext = _scanFrameKey.currentContext;

    if (previewContext == null || frameContext == null) {
      return null;
    }

    final previewObject = previewContext.findRenderObject();
    final frameObject = frameContext.findRenderObject();

    if (previewObject is! RenderBox ||
        frameObject is! RenderBox ||
        !previewObject.hasSize ||
        !frameObject.hasSize) {
      return null;
    }

    if (previewObject.size.isEmpty || frameObject.size.isEmpty) {
      return null;
    }

    final globalTopLeft = frameObject.localToGlobal(Offset.zero);
    final globalBottomRight = frameObject.localToGlobal(
      Offset(frameObject.size.width, frameObject.size.height),
    );

    final localTopLeft = previewObject.globalToLocal(globalTopLeft);
    final localBottomRight = previewObject.globalToLocal(globalBottomRight);

    final frame = Rect.fromPoints(localTopLeft, localBottomRight);
    final previewRect = Offset.zero & previewObject.size;
    final clippedFrame = frame.intersect(previewRect);

    if (clippedFrame.isEmpty) return null;

    return clippedFrame;
  }

  Future<File> _cropScanFrame({
    required XFile photo,
    required Rect frame,
    required Size viewport,
    required Size preview,
    required bool mirrored,
  }) async {
    final bytes = await photo.readAsBytes();
    final decodedImage = img.decodeImage(bytes);

    if (decodedImage == null) {
      throw StateError('Gambar tidak dapat dibaca.');
    }

    final image = img.bakeOrientation(decodedImage);
    final imageWidth = image.width.toDouble();
    final imageHeight = image.height.toDouble();

    if (viewport.isEmpty || preview.isEmpty) {
      throw StateError('Ukuran preview kamera tidak valid.');
    }

    final scale = math.max(
      viewport.width / preview.width,
      viewport.height / preview.height,
    );

    final renderedWidth = preview.width * scale;
    final renderedHeight = preview.height * scale;

    final offsetX = (renderedWidth - viewport.width) / 2;
    final offsetY = (renderedHeight - viewport.height) / 2;

    double normalizedLeft = (frame.left + offsetX) / renderedWidth;
    double normalizedRight = (frame.right + offsetX) / renderedWidth;
    final normalizedTop = (frame.top + offsetY) / renderedHeight;
    final normalizedBottom = (frame.bottom + offsetY) / renderedHeight;

    if (mirrored) {
      final previousLeft = normalizedLeft;
      normalizedLeft = 1.0 - normalizedRight;
      normalizedRight = 1.0 - previousLeft;
    }

    final previewRatio = preview.width / preview.height;
    final imageRatio = imageWidth / imageHeight;

    double visibleWidth = imageWidth;
    double visibleHeight = imageHeight;
    double imageOffsetX = 0;
    double imageOffsetY = 0;

    if (imageRatio > previewRatio) {
      visibleWidth = imageHeight * previewRatio;
      imageOffsetX = (imageWidth - visibleWidth) / 2;
    } else if (imageRatio < previewRatio) {
      visibleHeight = imageWidth / previewRatio;
      imageOffsetY = (imageHeight - visibleHeight) / 2;
    }

    final cropLeft = (imageOffsetX + normalizedLeft * visibleWidth)
        .ceil()
        .clamp(0, image.width - 1)
        .toInt();

    final cropTop = (imageOffsetY + normalizedTop * visibleHeight)
        .ceil()
        .clamp(0, image.height - 1)
        .toInt();

    final cropRight = (imageOffsetX + normalizedRight * visibleWidth)
        .floor()
        .clamp(cropLeft + 1, image.width)
        .toInt();

    final cropBottom = (imageOffsetY + normalizedBottom * visibleHeight)
        .floor()
        .clamp(cropTop + 1, image.height)
        .toInt();

    final cropWidth = cropRight - cropLeft;
    final cropHeight = cropBottom - cropTop;

    if (cropWidth <= 0 || cropHeight <= 0) {
      throw StateError('Area bingkai scan tidak valid.');
    }

    final croppedImage = img.copyCrop(
      image,
      x: cropLeft,
      y: cropTop,
      width: cropWidth,
      height: cropHeight,
    );

    final croppedFile = File('${photo.path}_smart_scan_crop.jpg');

    try {
      await croppedFile.writeAsBytes(
        img.encodeJpg(croppedImage, quality: 95),
        flush: true,
      );
      return croppedFile;
    } catch (_) {
      try {
        if (await croppedFile.exists()) {
          await croppedFile.delete();
        }
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _deleteTemporaryFile(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  // ========================================
  // PINDAI KAMERA (TOMBOL SHUTTER)
  // ========================================

  Future<void> _scanCamera() async {
    final controller = _camera;

    if (controller == null ||
        !_cameraReady ||
        _busy ||
        _adjustingFocus ||
        _changingFlash) {
      return;
    }

    final previewObject = _previewKey.currentContext?.findRenderObject();
    final previewSize = controller.value.previewSize;
    final frame = _getScanFrame();

    if (previewObject is! RenderBox ||
        !previewObject.hasSize ||
        previewSize == null ||
        frame == null) {
      _showMessage('Area scan belum siap. Coba lagi.');
      return;
    }

    final viewport = previewObject.size;
    final preview = Size(previewSize.height, previewSize.width);
    final mirrored =
        controller.description.lensDirection == CameraLensDirection.front;

    setState(() {
      _busy = true;
      _error = null;
    });

    unawaited(_scanHaptic());

    XFile? photo;
    File? croppedFile;

    try {
      // Hentikan stream AR sebelum mengambil foto resolusi penuh
      await _stopArStream(controller);

      final operations = _zoomOperations.toList();
      if (operations.isNotEmpty) {
        await Future.wait(operations);
      }

      final flashOperation = _flashOperation;
      if (flashOperation != null) {
        await flashOperation;
      }

      if (!mounted ||
          _disposing ||
          !_cameraReady ||
          !identical(_camera, controller)) {
        return;
      }

      photo = await controller.takePicture();

      if (!mounted ||
          _disposing ||
          !_cameraReady ||
          !identical(_camera, controller)) {
        return;
      }

      croppedFile = await _cropScanFrame(
        photo: photo,
        frame: frame,
        viewport: viewport,
        preview: preview,
        mirrored: mirrored,
      );

      if (!mounted ||
          _disposing ||
          !_cameraReady ||
          !identical(_camera, controller)) {
        return;
      }

      final result = await OcrPdfService.scanImagePath(
        croppedFile.path,
        sourceLang: 'en',
        targetLang: 'id',
        translate: false,
        mode: 'photo',
      );

      if (!mounted ||
          _disposing ||
          !_cameraReady ||
          !identical(_camera, controller)) {
        return;
      }

      final text = result.fullText.trim();

      if (text.isEmpty) {
        _showMessage('Tidak ada teks di dalam bingkai. Coba dekatkan kamera.');
        return;
      }

      _suspended = true;
      await _stopCamera();

      if (!mounted) return;

      await _openOcrResult(
        text,
        imagePath: croppedFile.path,
        sourceLabel: 'Kamera',
      );
    } on TranslationException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('Gagal memindai teks. Coba lagi.');
    } finally {
      await _deleteTemporaryFile(croppedFile);

      if (photo != null) {
        await _deleteTemporaryFile(File(photo.path));
      }

      if (mounted) {
        setState(() {
          _busy = false;
          _suspended = false;
        });

        _syncCamera();
        if (_cameraReady && _arEnabled) {
          unawaited(_startArStream());
        }
      }
    }
  }

  // ========================================
  // GALERI & IMPOR PDF
  // ========================================

  Future<void> _openGallery() async {
    if (_busy || _suspended) return;

    if (kIsWeb) {
      _showMessage('OCR foto tersedia di aplikasi Android.');
      return;
    }

    setState(() {
      _busy = true;
      _suspended = true;
    });

    try {
      await _stopCamera();
      if (!mounted) return;

      final photo = await _imagePicker.pickImage(source: ImageSource.gallery);
      if (!mounted || photo == null) return;

      final result = await OcrPdfService.scanImagePath(
        photo.path,
        sourceLang: 'en',
        targetLang: 'id',
        translate: false,
        mode: 'photo',
      );

      if (!mounted) return;

      final text = result.fullText.trim();
      if (text.isEmpty) {
        _showMessage('Tidak ditemukan teks pada foto.');
        return;
      }

      await _openOcrResult(text, imagePath: photo.path, sourceLabel: 'Galeri');
    } on TranslationException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('Gagal membaca foto dari galeri.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _suspended = false;
        });

        _syncCamera();
      }
    }
  }

  Future<void> _openImport() async {
    if (_busy || _suspended) return;

    setState(() {
      _suspended = true;
    });

    try {
      await _stopCamera();
      if (!mounted) return;

      final route = MaterialPageRoute<void>(
        builder: (_) => const S06ImportDocument(),
      );

      await Navigator.of(context).push<void>(route);
      await route.completed;
    } catch (_) {
      _showMessage('Gagal membuka impor dokumen.');
    } finally {
      if (mounted) {
        setState(() {
          _suspended = false;
        });

        _syncCamera();
      }
    }
  }

  // ========================================
  // LIVE CAMERA PREVIEW & AREA SCANNER
  // ========================================

  Widget _buildLivePreview() {
    final controller = _camera;

    if (controller == null || !controller.value.isInitialized) {
      return Container(
        color: navy,
        child: Center(
          child: _error == null
              ? CircularProgressIndicator(
                  color: colors.brandPrimary,
                  strokeWidth: 2.5,
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.camera_alt_outlined,
                      color: Colors.white54,
                      size: 40,
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 25),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _error = null;
                        });
                        _syncCamera();
                      },
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
        ),
      );
    }

    final size = controller.value.previewSize;

    if (size == null) {
      return CameraPreview(controller);
    }

    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size.height,
          height: size.width,
          child: CameraPreview(controller),
        ),
      ),
    );
  }

  Widget _buildFocusArea() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        // Sisakan ruang untuk header, petunjuk, kontrol, dan handle.
        final area = Rect.fromLTRB(24, 82, w - 24, h - 132);
        if (area.width <= 0 || area.height <= 0) {
          return const SizedBox.shrink();
        }
        final region = _focusRegion;
        final initial = Rect.fromLTRB(
          _frameHorizontal,
          h * _frameTop,
          w - _frameHorizontal,
          h * (1 - _frameBottom),
        ).intersect(area);
        final rect = region == null
            ? initial
            : Rect.fromLTRB(
                area.left + region.left * area.width,
                area.top + region.top * area.height,
                area.left + region.right * area.width,
                area.top + region.bottom * area.height,
              );
        // Gesture delta kumulatif via rect lokal, agar update cepat tidak
        // bergantung pada rebuild berikutnya.
        Widget handle(int dx, int dy) {
          final x = dx < 0
              ? rect.left
              : dx > 0
              ? rect.right
              : rect.center.dx;
          final y = dy < 0
              ? rect.top
              : dy > 0
              ? rect.bottom
              : rect.center.dy;
          return Positioned(
            key: ValueKey('focus-$dx-$dy'),
            left: x - 20,
            top: y - 20,
            width: 40,
            height: 40,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => _beginFocusGesture(),
              onPanUpdate: (details) {
                final r = _focusRegion;
                final current = r == null
                    ? rect
                    : Rect.fromLTRB(
                        area.left + r.left * area.width,
                        area.top + r.top * area.height,
                        area.left + r.right * area.width,
                        area.top + r.bottom * area.height,
                      );
                _updateFocus(current, area, details.delta, dx, dy);
              },
              onPanEnd: (_) => _endFocusGesture(),
              onPanCancel: _endFocusGesture,
              child: const SizedBox.expand(),
            ),
          );
        }

        return Listener(
          onPointerDown: (_) => _dismissFocusHint(),
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _FocusMaskPainter(rect)),
                ),
              ),
              Positioned.fromRect(
                rect: rect,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    IgnorePointer(
                      child: CustomPaint(
                        key: _scanFrameKey,
                        painter: _ScannerCornersPainter(),
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onPanStart: (_) => _beginFocusGesture(),
                      onPanUpdate: (details) {
                        final r = _focusRegion;
                        final current = r == null
                            ? rect
                            : Rect.fromLTRB(
                                area.left + r.left * area.width,
                                area.top + r.top * area.height,
                                area.left + r.right * area.width,
                                area.top + r.bottom * area.height,
                              );
                        _updateFocus(current, area, details.delta, 0, 0);
                      },
                      onPanEnd: (_) => _endFocusGesture(),
                      onPanCancel: _endFocusGesture,
                      child: _adjustingFocus
                          ? const SizedBox.expand()
                          : _buildArOverlay(),
                    ),
                  ],
                ),
              ),
              for (final dx in [-1, 0, 1])
                for (final dy in [-1, 0, 1])
                  if (dx != 0 || dy != 0) handle(dx, dy),
            ],
          ),
        );
      },
    );
  }

  Widget _buildScanner(double scanHeight) {
    final hasArResults = _arEnabled && _arBlocks.isNotEmpty;
    final showHint = _showFocusHint && !hasArResults && !_adjustingFocus;

    return Container(
      width: double.infinity,
      height: scanHeight,
      decoration: BoxDecoration(
        color: navy,
        borderRadius: BorderRadius.circular(32),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: SizedBox.expand(
              key: _previewKey,
              child: _buildLivePreview(),
            ),
          ),

          // ROI dinamis: crop live dan foto memakai GlobalKey yang sama.
          Positioned.fill(child: _buildFocusArea()),

          Positioned(
            top: 17,
            left: 17,
            right: 17,
            child: _buildScannerHeader(),
          ),

          // Petunjuk sementara; hasil AR tetap dapat dibuka setelah petunjuk hilang.
          if (showHint || hasArResults)
            Positioned(
              left: 20,
              right: 20,
              bottom: 78,
              child: Center(
                child: GestureDetector(
                  onTap: hasArResults
                      ? () => unawaited(_openArReview())
                      : _dismissFocusHint,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Text(
                      hasArResults
                          ? '${_arBlocks.length} blok • Lihat semua terjemahan'
                          : 'Geser bingkai • Tarik sudut',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ),
              ),
            ),

          Positioned(
            left: 17,
            right: 17,
            bottom: 16,
            child: _buildCameraBottomControls(),
          ),
        ],
      ),
    );
  }

  // ========================================
  // GALERI / PINDAI / IMPOR
  // ========================================

  Widget _buildActions() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _sideAction(
          icon: Icons.photo_library_outlined,
          label: 'Galeri',
          onTap: _busy || _suspended ? null : () => unawaited(_openGallery()),
        ),
        _buildScanButton(),
        _sideAction(
          icon: Icons.file_upload_outlined,
          label: 'Impor',
          onTap: _busy || _suspended ? null : () => unawaited(_openImport()),
        ),
      ],
    );
  }

  Widget _buildScanButton() {
    return Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(60),
          onTap: _cameraReady && !_busy && !_adjustingFocus && !_changingFlash
              ? () => unawaited(_scanCamera())
              : null,
          child: Container(
            width: 82,
            height: 82,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: colors.primary, width: 3),
            ),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.brandPrimary,
              ),
              child: _busy
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(
                      Icons.document_scanner_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          'Pindai',
          style: TextStyle(
            color: colors.primary,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _sideAction({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border.all(color: colors.border, width: 1.3),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(
              icon,
              color: onTap == null ? colors.inactive : colors.primary,
              size: 25,
            ),
          ),
          const SizedBox(height: 7),
          Text(label, style: TextStyle(color: colors.muted, fontSize: 12)),
        ],
      ),
    );
  }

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
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: List.generate(5, (index) {
          final selected = index == 1;

          return Expanded(
            child: InkWell(
              onTap: () => openTab(context, index),
              borderRadius: BorderRadius.circular(15),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 51,
                    height: 35,
                    decoration: BoxDecoration(
                      color: selected ? colors.selected : colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      icons[index],
                      color: selected ? colors.primary : colors.inactive,
                      size: 22,
                    ),
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[index],
                      style: TextStyle(
                        color: selected ? colors.primary : colors.muted,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontSize: 11,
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

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final scanHeight = (screenHeight * 0.59).clamp(360.0, 530.0).toDouble();
    final embedded = MainTabShell.isEmbedded(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Column(
                  children: [
                    _buildScanner(scanHeight),
                    const SizedBox(height: 22),
                    _buildActions(),
                    const SizedBox(height: 22),
                  ],
                ),
              ),
            ),
            if (!embedded) _buildBottomNavigation(),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _disposing = true;
    ++_cameraVersion;
    _arGeneration++;

    _zoomHideTimer?.cancel();

    WidgetsBinding.instance.removeObserver(this);
    SettingsStore.notifier.removeListener(_onSettingsChanged);

    final controller = _camera;
    _camera = null;

    if (controller != null) {
      unawaited(_disposeCameraSafely(controller));
    }

    super.dispose();
  }
}

// ==========================================
// BACKGROUND ISOLATE: CROP & ENCODE FRAME AR
// ==========================================

// Track menyimpan OCR terkonfirmasi, bukan pasangan OCR/terjemahan.
// Terjemahan dikelola cache di S04 agar tidak berubah setiap respons OCR.
class _ArTextTrack {
  Rect bounds;
  Rect _smoothed;
  OcrBlock? _confirmed;
  OcrBlock _pending;
  int _votes = 1;
  int misses = 0;

  _ArTextTrack(OcrBlock block)
    : bounds = rectOf(block),
      _smoothed = rectOf(block),
      _pending = block;

  static Rect rectOf(OcrBlock block) => Rect.fromLTWH(
    block.bbox.left,
    block.bbox.top,
    block.bbox.width,
    block.bbox.height,
  );

  static String _normalize(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static bool _same(OcrBlock a, OcrBlock b) =>
      _normalize(a.text) == _normalize(b.text);

  bool matchesText(OcrBlock block) {
    final confirmed = _confirmed;
    return _same(confirmed ?? _pending, block);
  }

  void observe(OcrBlock block) {
    misses = 0;
    bounds = rectOf(block);
    final confirmed = _confirmed;
    if (confirmed != null && _same(confirmed, block)) {
      _smoothed = Rect.lerp(_smoothed, bounds, 0.35)!;
      _pending = confirmed;
      _votes = 0;
      return;
    }
    if (_same(_pending, block)) {
      _votes++;
    } else {
      _pending = block;
      _votes = 1;
    }
    // Noise sesaat tidak mengganti hasil lama. Objek baru tetap bisa masuk.
    if (_votes >= (confirmed == null ? 2 : 4)) {
      _confirmed = _pending;
      _smoothed = bounds;
      _votes = 0;
    }
  }

  void miss() {
    misses++;
    _votes = 0;
  }

  OcrBlock? get displayBlock {
    final block = _confirmed;
    if (block == null) return null;
    return OcrBlock(
      text: block.text,
      translation: '',
      confidence: block.confidence,
      bbox: OcrBbox(
        left: _smoothed.left,
        top: _smoothed.top,
        width: _smoothed.width,
        height: _smoothed.height,
      ),
    );
  }
}

class _ArFramePayload {
  final int width;
  final int height;
  final bool isBgra;
  final int sensorOrientation;
  final bool mirrored;
  final double normLeft;
  final double normTop;
  final double normRight;
  final double normBottom;
  final Uint8List yBytes;
  final int yRowStride;
  final Uint8List uBytes;
  final Uint8List vBytes;
  final int uRowStride;
  final int uPixelStride;
  final int vRowStride;
  final int vPixelStride;

  const _ArFramePayload({
    required this.width,
    required this.height,
    required this.isBgra,
    required this.sensorOrientation,
    required this.mirrored,
    required this.normLeft,
    required this.normTop,
    required this.normRight,
    required this.normBottom,
    required this.yBytes,
    required this.yRowStride,
    required this.uBytes,
    required this.vBytes,
    required this.uRowStride,
    required this.uPixelStride,
    required this.vRowStride,
    required this.vPixelStride,
  });
}

Uint8List? _encodeArFrameCrop(_ArFramePayload p) {
  final rawW = p.width;
  final rawH = p.height;
  if (rawW <= 0 || rawH <= 0) return null;

  final isRotated90 = p.sensorOrientation == 90 || p.sensorOrientation == 270;
  final rotW = isRotated90 ? rawH : rawW;
  final rotH = isRotated90 ? rawW : rawH;

  final cropX1 = (p.normLeft * rotW).floor().clamp(0, rotW - 1);
  final cropY1 = (p.normTop * rotH).floor().clamp(0, rotH - 1);
  final cropX2 = (p.normRight * rotW).ceil().clamp(cropX1 + 1, rotW);
  final cropY2 = (p.normBottom * rotH).ceil().clamp(cropY1 + 1, rotH);

  final cropW = cropX2 - cropX1;
  final cropH = cropY2 - cropY1;
  if (cropW < 16 || cropH < 16) return null;

  const int maxDim = 560;
  final double downscale = math.min(1.0, maxDim / math.max(cropW, cropH));
  final int outW = math.max(16, (cropW * downscale).round());
  final int outH = math.max(16, (cropH * downscale).round());

  final outImg = img.Image(width: outW, height: outH);
  final yLen = p.yBytes.length;
  final uLen = p.uBytes.length;
  final vLen = p.vBytes.length;

  for (int oy = 0; oy < outH; oy++) {
    final py = (cropY1 + (oy / downscale)).round().clamp(0, rotH - 1);
    for (int ox = 0; ox < outW; ox++) {
      int px = (cropX1 + (ox / downscale)).round().clamp(0, rotW - 1);
      if (p.mirrored) {
        px = rotW - 1 - px;
      }

      int sx;
      int sy;
      switch (p.sensorOrientation) {
        case 90:
          sx = py;
          sy = rawH - 1 - px;
          break;
        case 270:
          sx = rawW - 1 - py;
          sy = px;
          break;
        case 180:
          sx = rawW - 1 - px;
          sy = rawH - 1 - py;
          break;
        default:
          sx = px;
          sy = py;
      }

      sx = sx.clamp(0, rawW - 1);
      sy = sy.clamp(0, rawH - 1);

      if (p.isBgra) {
        final idx = sy * p.yRowStride + sx * 4;
        if (idx + 2 < yLen) {
          outImg.setPixelRgb(
            ox,
            oy,
            p.yBytes[idx + 2],
            p.yBytes[idx + 1],
            p.yBytes[idx],
          );
        }
      } else {
        final yIdx = sy * p.yRowStride + sx;
        final uIdx = (sy >> 1) * p.uRowStride + (sx >> 1) * p.uPixelStride;
        final vIdx = (sy >> 1) * p.vRowStride + (sx >> 1) * p.vPixelStride;
        if (yIdx >= yLen || uIdx >= uLen || vIdx >= vLen) continue;

        final yVal = p.yBytes[yIdx];
        final uVal = p.uBytes[uIdx] - 128;
        final vVal = p.vBytes[vIdx] - 128;

        final r = (yVal + ((1436 * vVal) >> 10)).clamp(0, 255);
        final g = (yVal - ((352 * uVal + 731 * vVal) >> 10)).clamp(0, 255);
        final b = (yVal + ((1815 * uVal) >> 10)).clamp(0, 255);

        outImg.setPixelRgb(ox, oy, r, g, b);
      }
    }
  }

  return Uint8List.fromList(img.encodeJpg(outImg, quality: 78));
}

// ==========================================
// PAINTER EMPAT SUDUT SCANNER
// ==========================================

// Geometri bersama agar masker dan garis sudut selalu sejajar.
const double _focusStrokeWidth = 2.5;

double _focusCornerRadius(Size size) =>
    math.min(13.0, math.min(size.width, size.height) / 6);

class _ScannerCornersPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF8095FF)
      ..strokeWidth = _focusStrokeWidth
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final inset = _focusStrokeWidth / 2;
    if (size.width <= 2 * inset || size.height <= 2 * inset) return;

    final left = inset;
    final top = inset;
    final right = size.width - inset;
    final bottom = size.height - inset;
    final radius = math.max(0.0, _focusCornerRadius(size) - inset);
    final length = math.min(33.0, math.min(right - left, bottom - top) / 3);
    final arcRadius = Radius.circular(radius);

    final path = Path()
      ..moveTo(left, top + length)
      ..lineTo(left, top + radius)
      ..arcToPoint(Offset(left + radius, top), radius: arcRadius)
      ..lineTo(left + length, top)
      ..moveTo(right - length, top)
      ..lineTo(right - radius, top)
      ..arcToPoint(Offset(right, top + radius), radius: arcRadius)
      ..lineTo(right, top + length)
      ..moveTo(right, bottom - length)
      ..lineTo(right, bottom - radius)
      ..arcToPoint(Offset(right - radius, bottom), radius: arcRadius)
      ..lineTo(right - length, bottom)
      ..moveTo(left + length, bottom)
      ..lineTo(left + radius, bottom)
      ..arcToPoint(Offset(left, bottom - radius), radius: arcRadius)
      ..lineTo(left, bottom - length);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}

// Masker fokus hanya visual; koordinat crop memakai bingkai yang sama.
class _FocusMaskPainter extends CustomPainter {
  final Rect region;
  const _FocusMaskPainter(this.region);

  @override
  void paint(Canvas canvas, Size size) {
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(
        RRect.fromRectAndRadius(
          region,
          Radius.circular(_focusCornerRadius(region.size)),
        ),
      );
    canvas.drawPath(mask, Paint()..color = const Color(0x66000000));
  }

  @override
  bool shouldRepaint(covariant _FocusMaskPainter oldDelegate) =>
      oldDelegate.region != region;
}
