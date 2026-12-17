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
// (YOLOv8n + TrOCR-small + MarianMT / Offline)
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
        _arBlocks = const [];
        _arFullText = '';
        _arEmptyStreak = 0;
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
    final isViewportPortrait = viewport.height >= viewport.width;
    final preview = isViewportPortrait
        ? Size(
            math.min(previewSize.width, previewSize.height),
            math.max(previewSize.width, previewSize.height),
          )
        : Size(
            math.max(previewSize.width, previewSize.height),
            math.min(previewSize.width, previewSize.height),
          );
    if (viewport.isEmpty || preview.isEmpty) return;

    final scale = math.max(
      viewport.width / preview.width,
      viewport.height / preview.height,
    );
    final renderedWidth = preview.width * scale;
    final renderedHeight = preview.height * scale;
    final offsetX = (renderedWidth - viewport.width) / 2;
    final offsetY = (renderedHeight - viewport.height) / 2;

    final normLeft =
        ((frame.left + offsetX) / renderedWidth).clamp(0.0, 1.0).toDouble();
    final normRight =
        ((frame.right + offsetX) / renderedWidth).clamp(0.0, 1.0).toDouble();
    final normTop =
        ((frame.top + offsetY) / renderedHeight).clamp(0.0, 1.0).toDouble();
    final normBottom =
        ((frame.bottom + offsetY) / renderedHeight).clamp(0.0, 1.0).toDouble();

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
      previewRatio: preview.width / preview.height,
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

    unawaited(_processArFrame(payload, generation));
  }

  Future<void> _processArFrame(_ArFramePayload payload, int generation) async {
    try {
      final jpegBytes = await compute(_encodeArFrameCrop, payload);
      if (!mounted ||
          _disposing ||
          !_arEnabled ||
          _busy ||
          _suspended ||
          generation != _arGeneration ||
          jpegBytes == null ||
          jpegBytes.isEmpty) {
        return;
      }

      final result = await OcrPdfService.scanImageBytes(
        jpegBytes,
        filename: 'ar_frame.jpg',
        sourceLang: 'en',
        targetLang: 'id',
        translate: true,
        mode: 'realtime',
      );

      if (!mounted ||
          _disposing ||
          !_arEnabled ||
          _busy ||
          _suspended ||
          generation != _arGeneration) {
        return;
      }

      final validBlocks = result.blocks
          .where((b) => b.translation.trim().isNotEmpty)
          .toList(growable: false);

      if (validBlocks.isNotEmpty) {
        _arEmptyStreak = 0;
        setState(() {
          _arBlocks = validBlocks;
          _arImageWidth = result.imageWidth;
          _arImageHeight = result.imageHeight;
          _arFullText = result.fullText;
        });
      } else {
        // Anti-flicker: bersihkan overlay jika 3 frame berturut-turut kosong
        _arEmptyStreak++;
        if (_arEmptyStreak >= 3 && _arBlocks.isNotEmpty) {
          setState(() {
            _arBlocks = const [];
            _arFullText = '';
          });
        }
      }
    } catch (e) {
      debugPrint('AR frame dilewati: $e');
    } finally {
      _arProcessing = false;
      _lastArSentAt = DateTime.now();
    }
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
    _arGeneration++;
    _arProcessing = false;
    _arStreaming = false;
    _arBlocks = const [];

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
    });

    final Future<void> operation = controller.setZoomLevel(next).catchError(
      (Object _) {},
    );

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
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.28),
                ),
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
        final frameW = constraints.maxWidth;
        final frameH = constraints.maxHeight;
        if (frameW <= 0 || frameH <= 0) {
          return const SizedBox.shrink();
        }

        final scaleX = frameW / _arImageWidth;
        final scaleY = frameH / _arImageHeight;

        final sorted = [..._arBlocks]
          ..sort((a, b) {
            final dy = a.bbox.top.compareTo(b.bbox.top);
            return dy != 0 ? dy : a.bbox.left.compareTo(b.bbox.left);
          });

        final minW = math.min(40.0, frameW);
        final minH = math.min(20.0, frameH);
        final placedRects = <Rect>[];
        final widgets = <Widget>[];

        for (var i = 0; i < sorted.length; i++) {
          final block = sorted[i];
          final rawLeft = block.bbox.left * scaleX;
          final rawTop = block.bbox.top * scaleY;
          final rawWidth = block.bbox.width * scaleX;
          final rawHeight = block.bbox.height * scaleY;

          // Padding ekstra agar huruf asli di tepi atas/bawah/kanan tertutup penuh
          final boxWidth = math
              .max(rawWidth + 14.0, minW)
              .clamp(minW, frameW)
              .toDouble();
          final boxHeight = math
              .max(rawHeight + 10.0, minH)
              .clamp(minH, frameH)
              .toDouble();

          final left = (rawLeft - 7.0)
              .clamp(0.0, math.max(0.0, frameW - boxWidth))
              .toDouble();
          double top = (rawTop - 5.0)
              .clamp(0.0, math.max(0.0, frameH - boxHeight))
              .toDouble();

          // Hindari tumpukan vertikal tanpa menggeser terlalu jauh dari teks asli
          for (final prev in placedRects) {
            final overlapX =
                math.min(left + boxWidth, prev.right) -
                math.max(left, prev.left);
            if (overlapX > 8.0 &&
                top < prev.bottom + 2.0 &&
                top + boxHeight > prev.top) {
              final desiredTop = prev.bottom + 2.0;
              if (desiredTop - top <= 8.0) {
                top = desiredTop
                    .clamp(0.0, math.max(0.0, frameH - boxHeight))
                    .toDouble();
              }
            }
          }

          placedRects.add(Rect.fromLTWH(left, top, boxWidth, boxHeight));
          widgets.add(
            _buildArBubble(
              key: ValueKey('ar_${i}_${block.text}'),
              block: block,
              left: left,
              top: top,
              width: boxWidth,
              height: boxHeight,
            ),
          );
        }

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: widgets,
        );
      },
    );
  }

  double _fitArFontSize({
    required String text,
    required double maxWidth,
    required double maxHeight,
    required double minFont,
    required double maxFont,
  }) {
    double low = minFont;
    double high = maxFont;
    double best = minFont;

    for (int i = 0; i < 7; i++) {
      final mid = (low + high) / 2.0;
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: mid,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);

      final fits = tp.height <= maxHeight && tp.width <= maxWidth + 0.5;
      tp.dispose();

      if (fits) {
        best = mid;
        low = mid;
      } else {
        high = mid;
      }
    }
    return best;
  }

  Widget _buildArBubble({
    required Key key,
    required OcrBlock block,
    required double left,
    required double top,
    required double width,
    required double height,
  }) {
    final text = block.translation.trim();
    final isMultiLine = height >= 36.0 || text.length > 38;
    final availW = math.max(20.0, width - 16.0);
    final availH = math.max(12.0, height - 8.0);

    final fontSize = isMultiLine
        ? _fitArFontSize(
            text: text,
            maxWidth: availW,
            maxHeight: availH,
            minFont: 9.0,
            maxFont: 18.0,
          )
        : (availH * 0.72).clamp(10.0, 17.0).toDouble();

    return AnimatedPositioned(
      key: key,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      left: left,
      top: top,
      width: width,
      height: height,
      child: GestureDetector(
        onTap: () {
          if (_arFullText.trim().isNotEmpty) {
            unawaited(_openArReview());
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            // 100% solid opaque agar teks Inggris di belakang tidak tembus
            color: const Color(0xFF141A33),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.24),
              width: 0.9,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.32),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: isMultiLine ? Alignment.center : Alignment.centerLeft,
          child: isMultiLine
              ? Text(
                  text,
                  textAlign: TextAlign.center,
                  softWrap: true,
                  overflow: TextOverflow.fade,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    text,
                    maxLines: 1,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: fontSize,
                      fontWeight: FontWeight.w700,
                      height: 1.05,
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Future<void> _openArReview() async {
    if (_busy || _suspended || _arFullText.trim().isEmpty) return;

    final capturedText = _arFullText;

    setState(() {
      _suspended = true;
    });

    try {
      await _stopCamera();
      if (!mounted) return;

      await _openOcrResult(capturedText, sourceLabel: 'Kamera AR');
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
          onTap: _busy || _suspended ? null : () => unawaited(_openFullCamera()),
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

    if (controller == null || !_cameraReady || _busy || _changingFlash) {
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
        _showMessage(
          'Tidak ada teks di dalam bingkai. Coba dekatkan kamera.',
        );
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

  Widget _buildScanner(double scanHeight) {
    final hintText = _arEnabled
        ? (_arBlocks.isNotEmpty
              ? 'Ketuk kotak terjemahan AR untuk detail'
              : 'AR Live aktif • Arahkan ke teks bahasa Inggris')
        : 'Arahkan kamera ke teks yang jelas';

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

          // Bingkai Scan + Overlay AR Real-Time
          Positioned(
            left: _frameHorizontal,
            right: _frameHorizontal,
            top: scanHeight * _frameTop,
            bottom: scanHeight * _frameBottom,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      key: _scanFrameKey,
                      painter: _ScannerCornersPainter(),
                    ),
                  ),
                ),
                Positioned.fill(child: _buildArOverlay()),
              ],
            ),
          ),

          Positioned(top: 17, left: 17, right: 17, child: _buildScannerHeader()),

          Positioned(
            left: 20,
            right: 20,
            bottom: 66,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    hintText,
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
          onTap: _cameraReady && !_busy && !_changingFlash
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
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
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

class _ArFramePayload {
  final int width;
  final int height;
  final double previewRatio;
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
    required this.previewRatio,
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

  // Koreksi perbedaan rasio aspek antara stream mentah dan preview kamera
  final streamRatio = rotW / rotH;
  double visibleW = rotW.toDouble();
  double visibleH = rotH.toDouble();
  double streamOffsetX = 0.0;
  double streamOffsetY = 0.0;

  if (streamRatio > p.previewRatio) {
    visibleW = rotH * p.previewRatio;
    streamOffsetX = (rotW - visibleW) / 2.0;
  } else if (streamRatio < p.previewRatio) {
    visibleH = rotW / p.previewRatio;
    streamOffsetY = (rotH - visibleH) / 2.0;
  }

  final cropX1 = (streamOffsetX + p.normLeft * visibleW)
      .floor()
      .clamp(0, rotW - 1)
      .toInt();
  final cropY1 = (streamOffsetY + p.normTop * visibleH)
      .floor()
      .clamp(0, rotH - 1)
      .toInt();
  final cropX2 = (streamOffsetX + p.normRight * visibleW)
      .ceil()
      .clamp(cropX1 + 1, rotW)
      .toInt();
  final cropY2 = (streamOffsetY + p.normBottom * visibleH)
      .ceil()
      .clamp(cropY1 + 1, rotH)
      .toInt();

  final cropW = cropX2 - cropX1;
  final cropH = cropY2 - cropY1;
  if (cropW < 16 || cropH < 16) return null;

  // Resolusi 800 px agar teks lebih tajam untuk YOLOv8n + TrOCR-small
  const int maxDim = 800;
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

  return Uint8List.fromList(img.encodeJpg(outImg, quality: 85));
}

// ==========================================
// PAINTER EMPAT SUDUT SCANNER
// ==========================================

class _ScannerCornersPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF8095FF)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    const double length = 33;
    const double radius = 13;

    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(0, length)
      ..lineTo(0, radius)
      ..quadraticBezierTo(0, 0, radius, 0)
      ..lineTo(length, 0)
      ..moveTo(w - length, 0)
      ..lineTo(w - radius, 0)
      ..quadraticBezierTo(w, 0, w, radius)
      ..lineTo(w, length)
      ..moveTo(0, h - length)
      ..lineTo(0, h - radius)
      ..quadraticBezierTo(0, h, radius, h)
      ..lineTo(length, h)
      ..moveTo(w - length, h)
      ..lineTo(w - radius, h)
      ..quadraticBezierTo(w, h, w, h - radius)
      ..lineTo(w, h - length);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}