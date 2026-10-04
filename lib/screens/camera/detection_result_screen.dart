import 'dart:io';
// import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_paddle_ocr/flutter_paddle_ocr.dart';
import 'package:path_provider/path_provider.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:gal/gal.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';

// --- IMPORT FILE PENDUKUNG ---
import 'date_extractor.dart';
import 'bounding_box_painter.dart';

enum OcrFilter { original, grayscale, solid, dotMatrix }

class DetectionResultScreen extends StatefulWidget {
  final String imagePath;
  final String croppedImagePath;
  final String pureCroppedImagePath;
  final double imageWidth;
  final double imageHeight;
  final double boxX;
  final double boxY;
  final double boxWidth;
  final double boxHeight;
  final double confidence;

  const DetectionResultScreen({
    super.key,
    required this.imagePath,
    required this.croppedImagePath,
    required this.pureCroppedImagePath,
    required this.imageWidth,
    required this.imageHeight,
    required this.boxX,
    required this.boxY,
    required this.boxWidth,
    required this.boxHeight,
    required this.confidence,
  });

  @override
  State<DetectionResultScreen> createState() => _DetectionResultScreenState();
}

class _DetectionResultScreenState extends State<DetectionResultScreen> {
  String _recognizedText = "Sedang membaca teks...";
  String _parsedDate = "";
  String _displayImagePath = "";
  OcrFilter _selectedFilter = OcrFilter.grayscale;
  bool _isLoading = false;

  // --- PADDLE OCR ---
  PaddleOcr? _paddleOcr;

  bool get _isDateValid =>
      _parsedDate.isNotEmpty &&
          _parsedDate != "Format tanggal tidak dikenali";

  @override
  void initState() {
    super.initState();

    _displayImagePath = widget.croppedImagePath;

    _initializeAndRunOcr();
  }

  // ============================================================
  // PADDLE OCR - COPY MODEL DARI ASSETS KE APPLICATION STORAGE
  // ============================================================

  Future<String> _copyAssetToFile(String assetPath) async {
    final directory = await getApplicationSupportDirectory();

    final fileName = assetPath.split('/').last;
    final file = File('${directory.path}/$fileName');

    if (!await file.exists()) {
      final data = await rootBundle.load(assetPath);

      await file.writeAsBytes(
        data.buffer.asUint8List(),
        flush: true,
      );
    }

    return file.path;
  }

  // ============================================================
  // INISIALISASI PADDLE OCR
  // ============================================================

  Future<void> _initializePaddleOcr() async {
    final detPath = await _copyAssetToFile(
      'assets/models/paddle_ocr/det_db.nb',
    );

    final recPath = await _copyAssetToFile(
      'assets/models/paddle_ocr/rec_crnn.nb',
    );

    final dictPath = await _copyAssetToFile(
      'assets/models/paddle_ocr/ppocr_keys_v1.txt',
    );

    final clsPath = await _copyAssetToFile(
      'assets/models/paddle_ocr/cls.nb',
    );

    final source = ModelSource.filePaths(
      det: detPath,
      rec: recPath,
      dict: dictPath,
      cls: clsPath,
    );

    _paddleOcr = await PaddleOcr.create(
      source: source,
    );
  }

  // ============================================================
  // INISIALISASI PADDLE OCR + OCR PERTAMA
  // ============================================================

  Future<void> _initializeAndRunOcr() async {
    try {
      await _initializePaddleOcr();

      if (!mounted) return;

      await _applyFilterAndRunOcr(OcrFilter.grayscale);
    } catch (e) {
      debugPrint("Gagal menginisialisasi PaddleOCR: $e");

      if (mounted) {
        setState(() {
          _recognizedText = "Gagal menginisialisasi PaddleOCR: $e";
          _parsedDate = "Format tanggal tidak dikenali";
          _isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // INTERACTIVE FILTER ENGINE & RE-RUN OCR
  // ============================================================

  Future<void> _applyFilterAndRunOcr(OcrFilter filter) async {
    setState(() {
      _isLoading = true;
      _selectedFilter = filter;
      _recognizedText = "Memproses filter & memindai ulang...";
    });

    try {
      if (_paddleOcr == null) {
        throw Exception("PaddleOCR belum selesai diinisialisasi.");
      }

      String finalImagePath = "";

      // ========================================================
      // 1. CEK JIKA FILTER ORIGINAL, BYPASS OPENCV SEPENUHNYA
      // ========================================================

      if (filter == OcrFilter.original) {
        finalImagePath = widget.pureCroppedImagePath;
      }

      // ========================================================
      // 2. JIKA BUKAN ORIGINAL, GUNAKAN OPENCV
      // ========================================================

      else {
        final baseBytes =
        await File(widget.croppedImagePath).readAsBytes();

        final String outputPath =
            '${Directory.systemTemp.path}/filter_${filter.name}_${DateTime.now().millisecondsSinceEpoch}.jpg';

        cv.Mat matBase =
        cv.imdecode(baseBytes, cv.IMREAD_GRAYSCALE);

        cv.Mat matProcessed;

        switch (filter) {
        // ====================================================
        // GRAYSCALE
        // ====================================================

          case OcrFilter.grayscale:
            matProcessed = matBase.clone();
            break;

        // ====================================================
        // SOLID SHARP
        // ====================================================

          case OcrFilter.solid:
            var clahe = cv.createCLAHE(
              clipLimit: 2.0,
              tileGridSize: (8, 8),
            );

            cv.Mat matClahe = clahe.apply(matBase);

            cv.Mat matBlurSolid = cv.gaussianBlur(
              matClahe,
              (5, 5),
              0,
            );

            final (_, matThreshSolid) = cv.threshold(
              matBlurSolid,
              0,
              255,
              cv.THRESH_BINARY | cv.THRESH_OTSU,
            );

            matProcessed = matThreshSolid;

            matClahe.dispose();
            matBlurSolid.dispose();

            break;

        // ====================================================
        // DOT-MATRIX
        // ====================================================

          case OcrFilter.dotMatrix:
            cv.Mat matBlurDot =
            cv.medianBlur(matBase, 5);

            cv.Mat matThreshDot = cv.adaptiveThreshold(
              matBlurDot,
              255,
              cv.ADAPTIVE_THRESH_GAUSSIAN_C,
              cv.THRESH_BINARY,
              45,
              25,
            );

            cv.Mat kernelErode =
            cv.getStructuringElement(
              cv.MORPH_RECT,
              (6, 6),
            );

            cv.Mat matEroded = cv.erode(
              matThreshDot,
              kernelErode,
              iterations: 1,
            );

            cv.Mat kernelDilate =
            cv.getStructuringElement(
              cv.MORPH_RECT,
              (3, 3),
            );

            matProcessed = cv.dilate(
              matEroded,
              kernelDilate,
              iterations: 1,
            );

            matBlurDot.dispose();
            matThreshDot.dispose();
            kernelErode.dispose();
            matEroded.dispose();
            kernelDilate.dispose();

            break;

          default:
            matProcessed = matBase.clone();
        }

        final (success, finalBytes) =
        cv.imencode('.jpg', matProcessed);

        matBase.dispose();
        matProcessed.dispose();

        if (success) {
          await File(outputPath).writeAsBytes(finalBytes);

          finalImagePath = outputPath;
        } else {
          throw Exception(
            "Gagal melakukan encoding gambar OpenCV",
          );
        }
      }

      // ========================================================
      // 3. PROSES PADDLE OCR
      //    (PENGGANTI GOOGLE ML KIT)
      // ========================================================

      final imageBytes =
      await File(finalImagePath).readAsBytes();

      final results = await _paddleOcr!.recognize(
        imageBytes, runClassification: false,
      );

      // Gabungkan seluruh teks yang ditemukan PaddleOCR
      String rawText = results
          .map((result) => result.text)
          .join(' ');

      // ========================================================
      // 4. EKSTRAKSI TANGGAL MENGGUNAKAN REGEX
      //    TETAP SAMA SEPERTI VERSI ML KIT
      // ========================================================

      String cleanDate =
      DateExtractor.extractDateWithRegex(rawText);

      if (mounted) {
        setState(() {
          // Logika Teks Original vs Filter Lainnya
          if (filter == OcrFilter.original) {
            _recognizedText = rawText;
          } else {
            _recognizedText = rawText.isEmpty
                ? "Tidak ada teks yang terbaca dengan filter ini"
                : rawText.replaceAll('\n', ' ');
          }

          _parsedDate = cleanDate.isEmpty
              ? "Format tanggal tidak dikenali"
              : cleanDate;

          _displayImagePath = finalImagePath;

          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint(
        "Gagal mengeksekusi filter OCR: $e",
      );

      if (mounted) {
        setState(() {
          _recognizedText =
          "Error Sistem Pemindai: $e";

          _parsedDate =
          "Format tanggal tidak dikenali";

          _isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // DISPOSE PADDLE OCR
  // ============================================================

  @override
  void dispose() {
    _paddleOcr?.dispose();
    super.dispose();
  }

  // ============================================================
  // MANUAL DATE PICKER
  // ============================================================

  Future<void> _pickDateManual() async {
    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      keyboardType: TextInputType.text,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.dustyOrchid,
              onPrimary: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _parsedDate =
        "${picked.day.toString().padLeft(2, '0')} / "
            "${picked.month.toString().padLeft(2, '0')} / "
            "${picked.year}";
      });
    }
  }

  // ============================================================
  // DOWNLOAD FILTERED IMAGE
  // ============================================================

  Future<void> _downloadImage(String imagePath) async {
    try {
      await Gal.putImage(imagePath);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gambar berhasil disimpan ke Galeri!',
            style: AppTextStyles.bodyText.copyWith(
              color: Colors.white,
              fontSize: 13,
            ),
          ),
          backgroundColor: AppColors.mossGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(20),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Terjadi kesalahan: $e',
            style: AppTextStyles.bodyText.copyWith(
              color: Colors.white,
              fontSize: 13,
            ),
          ),
          backgroundColor: Colors.red.shade800,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // ============================================================
  // DOWNLOAD MAIN YOLO IMAGE
  // ============================================================

  final GlobalKey _mainImageKey = GlobalKey();

  Future<void> _downloadMainImage() async {
    try {
      RenderRepaintBoundary boundary =
      _mainImageKey.currentContext!.findRenderObject()
      as RenderRepaintBoundary;

      ui.Image image =
      await boundary.toImage(pixelRatio: 3.0);

      ByteData? byteData =
      await image.toByteData(
        format: ui.ImageByteFormat.png,
      );

      Uint8List pngBytes =
      byteData!.buffer.asUint8List();

      await Gal.putImageBytes(
        pngBytes,
        name:
        'YOLO_Result_${DateTime.now().millisecondsSinceEpoch}',
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gambar deteksi YOLO berhasil disimpan!',
            style: AppTextStyles.bodyText.copyWith(
              color: Colors.white,
              fontSize: 13,
            ),
          ),
          backgroundColor: AppColors.mossGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(20),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gagal menyimpan gambar utama: $e',
            style: AppTextStyles.bodyText.copyWith(
              color: Colors.white,
              fontSize: 13,
            ),
          ),
          backgroundColor: Colors.red.shade800,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // ============================================================
  // FILTER CHIP
  // ============================================================

  Widget _buildFilterChip(
      OcrFilter filter,
      String label,
      IconData icon,
      ) {
    final bool isSelected =
        _selectedFilter == filter;

    return Expanded(
      child: Padding(
        padding:
        const EdgeInsets.symmetric(horizontal: 4),
        child: InkWell(
          onTap: _isLoading
              ? null
              : () => _applyFilterAndRunOcr(filter),
          borderRadius:
          BorderRadius.circular(10),
          child: Container(
            padding:
            const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.dustyOrchid
                  : Colors.grey.shade100,
              borderRadius:
              BorderRadius.circular(10),
              border: Border.all(
                color: isSelected
                    ? AppColors.dustyOrchid
                    : Colors.grey.shade300,
              ),
            ),
            child: Column(
              mainAxisSize:
              MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: isSelected
                      ? Colors.white
                      : Colors.black54,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: isSelected
                        ? Colors.white
                        : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // BUILD UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    String messageDisplay = _parsedDate;

    double fontSizeDisplay = 20;

    Color colorDisplay =
        AppColors.mossGreen;

    Color bgColorDisplay =
    AppColors.mossGreen.withValues(
      alpha: 0.15,
    );

    Color borderDisplay =
    AppColors.mossGreen.withValues(
      alpha: 0.5,
    );

    if (!_isDateValid) {
      fontSizeDisplay = 15;

      if (_recognizedText ==
          "Sedang membaca teks...") {
        colorDisplay = Colors.grey.shade600;

        bgColorDisplay =
            Colors.grey.shade100;

        borderDisplay =
            Colors.grey.shade300;
      } else {
        colorDisplay =
            Colors.orange.shade900;

        bgColorDisplay =
            Colors.orange.withValues(
              alpha: 0.12,
            );

        borderDisplay =
            Colors.orange.withValues(
              alpha: 0.5,
            );

        if (_recognizedText
            .toUpperCase()
            .contains("DIPRODUKSI OLEH")) {
          messageDisplay =
          "AI Salah Lokasi!";
        }
      }
    }

    return Scaffold(
      backgroundColor: Colors.black,

      appBar: AppBar(
        title: const Text(
          'Scan Tanggal Kedaluwarsa',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor:
        AppColors.dustyOrchid,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
          ),
          onPressed: () =>
              Navigator.pop(context),
        ),
      ),

      body: Column(
        children: [
          // ======================================================
          // GAMBAR UTAMA + BOUNDING BOX YOLO
          // ======================================================

          Expanded(
            flex: 3,
            child: Container(
              color: Colors.black,
              width: double.infinity,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRect(
                      child: InteractiveViewer(
                        maxScale: 5.0,
                        minScale: 1.0,
                        child: Center(
                          child: AspectRatio(
                            aspectRatio:
                            widget.imageWidth /
                                widget.imageHeight,
                            child: RepaintBoundary(
                              key: _mainImageKey,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.file(
                                    File(
                                      widget.imagePath,
                                    ),
                                    fit: BoxFit.fill,
                                  ),
                                  CustomPaint(
                                    painter:
                                    BoundingBoxPainter(
                                      boxX: widget.boxX,
                                      boxY: widget.boxY,
                                      boxW:
                                      widget.boxWidth,
                                      boxH:
                                      widget.boxHeight,
                                      imgW:
                                      widget.imageWidth,
                                      imgH:
                                      widget.imageHeight,
                                      confidence:
                                      widget.confidence,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  Positioned(
                    top: 12,
                    right: 12,
                    child: InkWell(
                      onTap:
                      _downloadMainImage,
                      borderRadius:
                      BorderRadius.circular(8),
                      child: Container(
                        padding:
                        const EdgeInsets.all(8),
                        decoration:
                        BoxDecoration(
                          color: AppColors
                              .dustyOrchid
                              .withOpacity(0.15),
                          borderRadius:
                          BorderRadius.circular(
                              8),
                          border: Border.all(
                            color: AppColors
                                .dustyOrchid
                                .withOpacity(0.4),
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.download_rounded,
                          color:
                          AppColors.dustyOrchid,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ======================================================
          // BAGIAN HASIL OCR
          // ======================================================

          Container(
            padding:
            const EdgeInsets.fromLTRB(
              20,
              16,
              20,
              32,
            ),
            width: double.infinity,
            decoration:
            const BoxDecoration(
              color: Colors.white,
              borderRadius:
              BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize:
                MainAxisSize.min,
                crossAxisAlignment:
                CrossAxisAlignment.start,
                children: [
                  Text(
                    "Pilihan Filter Gambar (Klik jika tanggal salah):",
                    style: AppTextStyles.bodyText
                        .copyWith(
                      fontWeight:
                      FontWeight.bold,
                      color:
                      Colors.grey.shade800,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Row(
                    children: [
                      _buildFilterChip(
                        OcrFilter.original,
                        "Original",
                        Icons.image_outlined,
                      ),
                      _buildFilterChip(
                        OcrFilter.grayscale,
                        "Grayscale",
                        Icons.filter_b_and_w_rounded,
                      ),
                      _buildFilterChip(
                        OcrFilter.solid,
                        "Solid Sharp",
                        Icons.hdr_strong_rounded,
                      ),
                      _buildFilterChip(
                        OcrFilter.dotMatrix,
                        "Dot-Matrix",
                        Icons.blur_circular_rounded,
                      ),
                    ],
                  ),

                  const SizedBox(height: 4),

                  // ==================================================
                  // DETAIL ANALISIS AI
                  // ==================================================

                  Theme(
                    data: Theme.of(context)
                        .copyWith(
                      dividerColor:
                      Colors.transparent,
                      listTileTheme:
                      const ListTileThemeData(
                        dense: true,
                        minVerticalPadding: 0,
                      ),
                    ),
                    child: ExpansionTile(
                      tilePadding:
                      EdgeInsets.zero,
                      childrenPadding:
                      EdgeInsets.zero,
                      title: Text(
                        "Detail Analisis AI",
                        style: AppTextStyles
                            .bodyText
                            .copyWith(
                          fontWeight:
                          FontWeight.bold,
                          color: AppColors
                              .dustyOrchid,
                        ),
                      ),
                      children: [
                        Align(
                          alignment:
                          Alignment.centerLeft,
                          child: Text(
                            "Citra Optimasi Sensor (OpenCV):",
                            style:
                            AppTextStyles
                                .bodyText
                                .copyWith(
                              fontWeight:
                              FontWeight.bold,
                              color: Colors
                                  .grey
                                  .shade600,
                              fontSize: 12,
                            ),
                          ),
                        ),

                        const SizedBox(
                          height: 6,
                        ),

                        Container(
                          height: 65,
                          width: double.infinity,
                          decoration:
                          BoxDecoration(
                            border: Border.all(
                              color: Colors
                                  .grey
                                  .shade300,
                            ),
                            color: Colors
                                .grey
                                .shade100,
                            borderRadius:
                            BorderRadius
                                .circular(8),
                          ),
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: ClipRRect(
                                  borderRadius:
                                  BorderRadius
                                      .circular(
                                      7),
                                  child:
                                  _displayImagePath
                                      .isNotEmpty
                                      ? Image.file(
                                    File(
                                      _displayImagePath,
                                    ),
                                    fit: BoxFit
                                        .contain,
                                  )
                                      : Container(),
                                ),
                              ),

                              if (_isLoading)
                                Container(
                                  color:
                                  Colors.white70,
                                  child:
                                  const Center(
                                    child:
                                    SizedBox(
                                      height: 20,
                                      width: 20,
                                      child:
                                      CircularProgressIndicator(
                                        strokeWidth:
                                        2.5,
                                        color: AppColors
                                            .dustyOrchid,
                                      ),
                                    ),
                                  ),
                                ),

                              if (_displayImagePath
                                  .isNotEmpty &&
                                  !_isLoading)
                                Positioned(
                                  right: 8,
                                  bottom: 8,
                                  child:
                                  InkWell(
                                    onTap: () =>
                                        _downloadImage(
                                          _displayImagePath,
                                        ),
                                    borderRadius:
                                    BorderRadius
                                        .circular(
                                        8),
                                    child:
                                    Container(
                                      padding:
                                      const EdgeInsets
                                          .all(6),
                                      decoration:
                                      BoxDecoration(
                                        color: AppColors
                                            .dustyOrchid
                                            .withOpacity(
                                            0.12),
                                        borderRadius:
                                        BorderRadius
                                            .circular(
                                            8),
                                        border:
                                        Border.all(
                                          color: AppColors
                                              .dustyOrchid
                                              .withOpacity(
                                              0.3),
                                          width: 1,
                                        ),
                                      ),
                                      child:
                                      const Icon(
                                        Icons
                                            .download_rounded,
                                        color: AppColors
                                            .dustyOrchid,
                                        size: 16,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),

                        const SizedBox(
                          height: 12,
                        ),

                        Align(
                          alignment:
                          Alignment.centerLeft,
                          child: Text(
                            "Teks Mentah (PaddleOCR):",
                            style:
                            AppTextStyles
                                .bodyText
                                .copyWith(
                              fontWeight:
                              FontWeight.bold,
                              color: Colors
                                  .grey
                                  .shade600,
                              fontSize: 12,
                            ),
                          ),
                        ),

                        const SizedBox(
                          height: 4,
                        ),

                        Align(
                          alignment:
                          Alignment.centerLeft,
                          child: Text(
                            _recognizedText,
                            style:
                            AppTextStyles
                                .bodyText
                                .copyWith(
                              color:
                              Colors.black87,
                              fontSize: 13,
                            ),
                            maxLines: 2,
                            overflow:
                            TextOverflow
                                .ellipsis,
                          ),
                        ),

                        const SizedBox(
                          height: 8,
                        ),
                      ],
                    ),
                  ),

                  const Padding(
                    padding:
                    EdgeInsets.symmetric(
                      vertical: 8,
                    ),
                    child: Divider(
                      height: 1,
                      thickness: 1,
                    ),
                  ),

                  // ==================================================
                  // HASIL TANGGAL
                  // ==================================================

                  Text(
                    "Tanggal Kedaluwarsa:",
                    style: AppTextStyles.heading2
                        .copyWith(
                      fontSize: 16,
                    ),
                  ),

                  const SizedBox(
                    height: 12,
                  ),

                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding:
                          const EdgeInsets
                              .symmetric(
                            vertical: 14,
                            horizontal: 8,
                          ),
                          decoration:
                          BoxDecoration(
                            color:
                            bgColorDisplay,
                            borderRadius:
                            BorderRadius
                                .circular(12),
                            border: Border.all(
                              color:
                              borderDisplay,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              messageDisplay,
                              textAlign:
                              TextAlign.center,
                              style: AppTextStyles
                                  .heading2
                                  .copyWith(
                                color:
                                colorDisplay,
                                fontSize:
                                fontSizeDisplay,
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(
                        width: 12,
                      ),

                      InkWell(
                        onTap: () =>
                            Navigator.pop(
                                context),
                        borderRadius:
                        BorderRadius.circular(
                            12),
                        child: Container(
                          padding:
                          const EdgeInsets
                              .all(12),
                          decoration:
                          BoxDecoration(
                            border: Border.all(
                              color: Colors
                                  .grey
                                  .shade300,
                            ),
                            borderRadius:
                            BorderRadius
                                .circular(12),
                          ),
                          child: const Icon(
                            Icons
                                .camera_alt_outlined,
                            color:
                            Colors.black87,
                          ),
                        ),
                      ),

                      const SizedBox(
                        width: 8,
                      ),

                      InkWell(
                        onTap:
                        _pickDateManual,
                        borderRadius:
                        BorderRadius.circular(
                            12),
                        child: Container(
                          padding:
                          const EdgeInsets
                              .all(12),
                          decoration:
                          BoxDecoration(
                            border: Border.all(
                              color: Colors
                                  .grey
                                  .shade300,
                            ),
                            borderRadius:
                            BorderRadius
                                .circular(12),
                          ),
                          child: const Icon(
                            Icons.edit_outlined,
                            color:
                            Colors.black87,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(
                    height: 20,
                  ),

                  // ==================================================
                  // BUTTON
                  // ==================================================

                  Row(
                    children: [
                      Expanded(
                        child:
                        OutlinedButton(
                          onPressed: () =>
                              Navigator.pop(
                                  context),
                          style: OutlinedButton
                              .styleFrom(
                            padding:
                            const EdgeInsets
                                .symmetric(
                              vertical: 16,
                            ),
                            side:
                            const BorderSide(
                              color: AppColors
                                  .dustyOrchid,
                              width: 1.5,
                            ),
                            shape:
                            RoundedRectangleBorder(
                              borderRadius:
                              BorderRadius
                                  .circular(
                                  12),
                            ),
                          ),
                          child: Text(
                            "Batal",
                            style:
                            AppTextStyles
                                .bodyText
                                .copyWith(
                              color: AppColors
                                  .dustyOrchid,
                              fontWeight:
                              FontWeight
                                  .bold,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(
                        width: 16,
                      ),

                      Expanded(
                        child:
                        ElevatedButton(
                          onPressed: () {
                            if (_parsedDate ==
                                "Format tanggal tidak dikenali" ||
                                _parsedDate
                                    .isEmpty) {
                              ScaffoldMessenger
                                  .of(
                                  context)
                                  .showSnackBar(
                                SnackBar(
                                  content:
                                  Text(
                                    "⚠️ Tanggal belum terbaca! Silakan edit tanggal secara manual dengan ikon pensil atau coba filter gambar lain.",
                                    style:
                                    AppTextStyles
                                        .bodyText
                                        .copyWith(
                                      color:
                                      Colors
                                          .white,
                                      fontSize:
                                      13,
                                    ),
                                  ),
                                  backgroundColor:
                                  Colors
                                      .red
                                      .shade800,
                                  behavior:
                                  SnackBarBehavior
                                      .floating,
                                  shape:
                                  RoundedRectangleBorder(
                                    borderRadius:
                                    BorderRadius
                                        .circular(
                                        10),
                                  ),
                                  margin:
                                  EdgeInsets.only(
                                    bottom:
                                    MediaQuery.of(
                                        context)
                                        .size
                                        .height *
                                        0.15,
                                    left: 20,
                                    right: 20,
                                  ),
                                  duration:
                                  const Duration(
                                    seconds: 3,
                                  ),
                                ),
                              );

                              return;
                            }

                            Navigator.pop(
                              context,
                              {
                                'date':
                                _parsedDate,
                                'imagePath':
                                _displayImagePath,
                              },
                            );
                          },
                          style:
                          ElevatedButton
                              .styleFrom(
                            backgroundColor:
                            AppColors
                                .dustyOrchid,
                            padding:
                            const EdgeInsets
                                .symmetric(
                              vertical: 16,
                            ),
                            shape:
                            RoundedRectangleBorder(
                              borderRadius:
                              BorderRadius
                                  .circular(
                                  12),
                            ),
                          ),
                          child: Text(
                            "Tambahkan",
                            style:
                            AppTextStyles
                                .bodyText
                                .copyWith(
                              color:
                              Colors.white,
                              fontWeight:
                              FontWeight
                                  .bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}