import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';

import 'detection_result_screen.dart';
import 'yolo_detector.dart';
import 'camera_info_sheet.dart';

List<CameraDescription> cameras = [];

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  Future<void>? _initializeControllerFuture;
  final ImagePicker _picker = ImagePicker();

  // Memanggil kelas YoloDetector yang dibuat
  final YoloDetector _yoloDetector = YoloDetector();

  bool _isFlashOn = false;
  bool _isProcessing = false;
  Offset? _tapPosition;

  @override
  void initState() {
    super.initState();
    _yoloDetector.loadModel(); // Panggil fungsi dari file terpisah
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      if (cameras.isEmpty) cameras = await availableCameras();
      if (cameras.isNotEmpty) {
        _controller = CameraController(cameras[0], ResolutionPreset.high, enableAudio: false);
        _initializeControllerFuture = _controller!.initialize();
        await _initializeControllerFuture;
        await _controller!.setFocusMode(FocusMode.auto);
        if (mounted) setState(() {});
      }
    } catch (e) {
      debugPrint("Gagal inisialisasi kamera: $e");
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _yoloDetector.close(); // Tutup model YOLO
    super.dispose();
  }

  Future<void> _handleTapToFocus(TapUpDetails details, BoxConstraints constraints) async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    final double x = details.localPosition.dx / constraints.maxWidth;
    final double y = details.localPosition.dy / constraints.maxHeight;
    final Offset focusPoint = Offset(x, y);

    try {
      setState(() => _tapPosition = details.localPosition);
      await _controller!.setFocusPoint(focusPoint);
      await _controller!.setExposurePoint(focusPoint);
      Future.delayed(const Duration(seconds: 1), () {
        if (mounted) setState(() => _tapPosition = null);
      });
    } catch (e) {
      debugPrint("Gagal mengunci fokus manual: $e");
    }
  }

  // --- MENGGUNAKAN YOLODETECTOR ---
  Future<void> _executeAiProcessing(String imagePath) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);

    try {
      // Proses AI dilempar ke file yolo_detector.dart
      final detectionResult = await _yoloDetector.processImage(imagePath);

      if (mounted) {
        if (detectionResult != null) {
          // Jika berhasil, pindah halaman dengan membawa data
          final result = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => DetectionResultScreen(
                imagePath: detectionResult['imagePath'],
                croppedImagePath: detectionResult['croppedImagePath'],
                pureCroppedImagePath: detectionResult['pureCroppedImagePath'],
                imageWidth: detectionResult['imageWidth'],
                imageHeight: detectionResult['imageHeight'],
                boxX: detectionResult['boxX'],
                boxY: detectionResult['boxY'],
                boxWidth: detectionResult['boxWidth'],
                boxHeight: detectionResult['boxHeight'],
                confidence: detectionResult['confidence'],
                // --- PENAMBAHAN LEMPARAN DATA WAKTU UNTUK JURNAL ---
                waktuPraYolo: detectionResult['waktuPraPemrosesan'] ?? 0,
                waktuInferensiYolo: detectionResult['waktuInferensi'] ?? 0,
                waktuCropYolo: detectionResult['waktuCrop'] ?? 0,
                waktuTotalYolo: detectionResult['waktuTotalYolo'] ?? 0,
              ),
            ),
          );

          if (result != null && mounted) {
            result['imagePath'] = detectionResult['previewPath'];
            Navigator.pop(context, result);
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: Colors.white),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'AI tidak menemukan tanggal. Ketuk layar pada teks agar fokus, lalu foto ulang!',
                      style: AppTextStyles.bodyText.copyWith(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ],
              ),
              backgroundColor: Colors.red.shade800,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              margin: const EdgeInsets.only(bottom: 170, left: 24, right: 24),
              duration: const Duration(seconds: 4),
              elevation: 4,
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _takePicture() async {
    try {
      await _initializeControllerFuture;
      final image = await _controller!.takePicture();
      await _executeAiProcessing(image.path);
    } catch (e) {
      debugPrint("Gagal ambil foto: $e");
    }
  }

  Future<void> _pickFromGallery() async {
    final XFile? pickedFile = await _picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      await _executeAiProcessing(pickedFile.path);
    }
  }

  void _toggleFlash() async {
    if (_controller != null) {
      _isFlashOn = !_isFlashOn;
      await _controller!.setFlashMode(_isFlashOn ? FlashMode.torch : FlashMode.off);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: AppColors.dustyOrchid, elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text("Scan Tanggal Kedaluwarsa", style: AppTextStyles.heading2.copyWith(color: Colors.white, fontSize: 16)),
        centerTitle: true,
        // Panggil Info Sheet dari file terpisah
        actions: [IconButton(icon: const Icon(Icons.info_outline_rounded, color: Colors.white), onPressed: () => CameraInfoSheet.show(context))],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: Container(
                  width: double.infinity, color: Colors.black,
                  child: _controller == null || !_controller!.value.isInitialized
                      ? const Center(child: CircularProgressIndicator(color: Colors.white))
                      : LayoutBuilder(
                    builder: (context, constraints) {
                      return GestureDetector(
                        onTapUp: (details) => _handleTapToFocus(details, constraints),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: constraints.maxWidth,
                              height: constraints.maxHeight,
                              child: ClipRect(
                                child: FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                    width: _controller!.value.previewSize!.height,
                                    height: _controller!.value.previewSize!.width,
                                    child: CameraPreview(_controller!),
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              width: 250, height: 100,
                              decoration: BoxDecoration(
                                  border: Border.all(color: Colors.white.withOpacity(0.5), width: 2),
                                  borderRadius: BorderRadius.circular(12)
                              ),
                            ),
                            if (_tapPosition != null)
                              Positioned(
                                left: _tapPosition!.dx - 30,
                                top: _tapPosition!.dy - 30,
                                child: Container(
                                  width: 60, height: 60,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.amberAccent, width: 2),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              Container(
                width: double.infinity, color: Colors.white,
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    height: 150,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(icon: const Icon(Icons.photo_size_select_actual_outlined, size: 30), onPressed: _pickFromGallery),
                        InkWell(
                          onTap: _takePicture,
                          child: Container(
                            height: 75, width: 75,
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.black, width: 3)),
                            child: Center(
                              child: Container(height: 60, width: 60, decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle)),
                            ),
                          ),
                        ),
                        IconButton(icon: Icon(_isFlashOn ? Icons.flash_on : Icons.flash_off, size: 30), onPressed: _toggleFlash),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_isProcessing)
            Container(
              color: Colors.black.withOpacity(0.7),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: AppColors.dustyOrchid),
                    const SizedBox(height: 16),
                    Text(
                      "Menganalisis Tanggal...",
                      style: AppTextStyles.heading2.copyWith(color: Colors.white),
                    )
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}