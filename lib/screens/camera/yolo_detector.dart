import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class YoloDetector {
  Interpreter? _interpreter;

  // Memuat model YOLO
  Future<void> loadModel() async {
    try {
      _interpreter = await Interpreter.fromAsset('assets/models/best_float32.tflite');
      debugPrint('🤖 ✅ Model YOLO berhasil dimuat!');
    } catch (e) {
      debugPrint('🤖 ❌ Gagal memuat model YOLO: $e');
    }
  }

  // Menutup model untuk menghemat memori
  void close() {
    _interpreter?.close();
  }

  // Proses utama
  Future<Map<String, dynamic>?> processImage(String path) async {
    if (_interpreter == null) return null;

    try {
      // ⏱️ MULAI PENGHITUNGAN WAKTU
      final stopwatch = Stopwatch()..start();
      int waktuLap = 0;

      debugPrint("🤖 1. Membaca file gambar...");
      final bytes = await File(path).readAsBytes();

      debugPrint("🤖 2. Decoding gambar (Bisa memakan memori)...");
      img.Image? originalImage = img.decodeImage(bytes);
      if (originalImage == null) return null;

      debugPrint("🤖 3. Memperbaiki orientasi...");
      originalImage = img.bakeOrientation(originalImage);

      const int yoloInputSize = 768;
      debugPrint("🤖 4. Letterbox resize ke $yoloInputSize...");
      img.Image letterboxedImage = _letterboxImage(originalImage, yoloInputSize);

      debugPrint("🤖 5. Membuat Tensor Buffer (MENCEGAH SIGSEGV CRASH)...");
      var inputBuffer = Float32List(1 * yoloInputSize * yoloInputSize * 3);
      int pixelIndex = 0;
      for (int y = 0; y < yoloInputSize; y++) {
        for (int x = 0; x < yoloInputSize; x++) {
          final pixel = letterboxedImage.getPixel(x, y);
          inputBuffer[pixelIndex++] = pixel.r / 255.0;
          inputBuffer[pixelIndex++] = pixel.g / 255.0;
          inputBuffer[pixelIndex++] = pixel.b / 255.0;
        }
      }

      debugPrint("🤖 6. Menyiapkan Output Buffer...");
      var outputShape = _interpreter!.getOutputTensor(0).shape;
      int outDim1 = outputShape[1];
      int outDim2 = outputShape[2];
      var outputBuffer = Float32List(outputShape[0] * outDim1 * outDim2);

      // ⏱️ CATAT WAKTU PRA-PEMROSESAN
      final waktuPraPemrosesan = stopwatch.elapsedMilliseconds - waktuLap;
      waktuLap = stopwatch.elapsedMilliseconds;

      debugPrint("🤖 7. Menjalankan TFLite Model...");
      _interpreter!.run(inputBuffer.buffer, outputBuffer.buffer);

      // ⏱️ CATAT WAKTU INFERENSI (AI BEKERJA)
      final waktuInferensi = stopwatch.elapsedMilliseconds - waktuLap;
      waktuLap = stopwatch.elapsedMilliseconds;

      debugPrint("🤖 8. Membaca matriks hasil deteksi...");
      double maxConf = 0.0;
      int bestIdx = -1;

      for (int i = 0; i < outDim2; i++) {
        int confIndex = (4 * outDim2) + i;
        double conf = outputBuffer[confIndex];
        if (conf > maxConf) {
          maxConf = conf;
          bestIdx = i;
        }
      }

      if (bestIdx != -1 && maxConf > 0.3) {
        debugPrint("🤖 9. Objek ditemukan! Confidence: ${(maxConf * 100).toStringAsFixed(1)}%");
        return await _cropAndProcess(
            path, originalImage, outputBuffer, bestIdx, yoloInputSize, outDim2,
            stopwatch, waktuLap, waktuPraPemrosesan, waktuInferensi
        );
      }

      stopwatch.stop();
      debugPrint("🤖 9. AI tidak yakin (Confidence di bawah standar).");
      return null;
    } catch (e) {
      debugPrint("🤖 Error kritis di YoloDetector: $e");
      return null;
    }
  }

  // Pemotongan gambar
  Future<Map<String, dynamic>?> _cropAndProcess(
      String path, img.Image originalImage, Float32List outputBuffer,
      int bestIdx, int yoloInputSize, int outDim2,
      Stopwatch stopwatch, int waktuLap, int waktuPraPemrosesan, int waktuInferensi) async {
    try {
      debugPrint("🤖 10. Memulai proses crop presisi...");

      double xCenter = outputBuffer[(0 * outDim2) + bestIdx];
      double yCenter = outputBuffer[(1 * outDim2) + bestIdx];
      double boxWidth = outputBuffer[(2 * outDim2) + bestIdx];
      double boxHeight = outputBuffer[(3 * outDim2) + bestIdx];
      double confidence = outputBuffer[(4 * outDim2) + bestIdx];

      if (boxWidth <= 2.0) {
        xCenter *= yoloInputSize; yCenter *= yoloInputSize;
        boxWidth *= yoloInputSize; boxHeight *= yoloInputSize;
      }

      double xMin = xCenter - (boxWidth / 2);
      double yMin = yCenter - (boxHeight / 2);

      int origW = originalImage.width;
      int origH = originalImage.height;
      double scale = yoloInputSize / (origW > origH ? origW : origH);
      int xOffset = ((yoloInputSize - (origW * scale)) / 2).round();
      int yOffset = ((yoloInputSize - (origH * scale)) / 2).round();

      int finalX = ((xMin - xOffset) / scale).round();
      int finalY = ((yMin - yOffset) / scale).round();
      int finalW = (boxWidth / scale).round();
      int finalH = (boxHeight / scale).round();

      int padX = (finalW * 0.05).round();
      int padY = (finalH * 0.20).round();

      int cropX = (finalX - padX).clamp(0, origW);
      int cropY = (finalY - padY).clamp(0, origH);
      int cropW = (finalW + (padX * 2)).clamp(0, origW - cropX);
      int cropH = (finalH + (padY * 2)).clamp(0, origH - cropY);

      img.Image croppedImage = img.copyCrop(originalImage, x: cropX, y: cropY, width: cropW, height: cropH);
      img.Image upscaleImage = img.copyResize(croppedImage, width: finalW * 3, height: finalH * 3);

      final String uniqueId = DateTime.now().millisecondsSinceEpoch.toString();

      final String pureOcrPath = '${Directory.systemTemp.path}/pure_crop_$uniqueId.jpg';
      await File(pureOcrPath).writeAsBytes(img.encodeJpg(croppedImage));

      debugPrint("🤖 11. Menyimpan hasil gambar (Bypass OpenCV)...");
      final String finalOcrPath = '${Directory.systemTemp.path}/base_crop_$uniqueId.jpg';
      await File(finalOcrPath).writeAsBytes(img.encodeJpg(upscaleImage));

      img.drawRect(
        originalImage,
        x1: finalX, y1: finalY, x2: finalX + finalW, y2: finalY + finalH,
        color: img.ColorRgb8(50, 205, 50), thickness: 15,
      );

      int luasPadX = (finalW * 1.0).round();
      int luasPadY = (finalH * 1.5).round();

      int luasCropX = (finalX - luasPadX).clamp(0, origW);
      int luasCropY = (finalY - luasPadY).clamp(0, origH);
      int luasCropW = (finalW + (luasPadX * 2)).clamp(0, origW - luasCropX);
      int luasCropH = (finalH + (luasPadY * 2)).clamp(0, origH - luasCropY);

      img.Image luasCroppedImage = img.copyCrop(originalImage, x: luasCropX, y: luasCropY, width: luasCropW, height: luasCropH);

      final previewPath = '${Directory.systemTemp.path}/preview_box_$uniqueId.jpg';
      await File(previewPath).writeAsBytes(img.encodeJpg(luasCroppedImage));

      // ⏱️ CATAT WAKTU PASCA-PEMROSESAN & CROP
      final waktuPascaPemrosesan = stopwatch.elapsedMilliseconds - waktuLap;
      stopwatch.stop();

      final totalWaktu = waktuPraPemrosesan + waktuInferensi + waktuPascaPemrosesan;

      debugPrint("📊 WAKTU YOLO -> Pra: ${waktuPraPemrosesan}ms | Inferensi: ${waktuInferensi}ms | Crop: ${waktuPascaPemrosesan}ms | Total: ${totalWaktu}ms");
      debugPrint("🤖 12. Selesai! Melempar data ke layar UI.");

      return {
        'imagePath': path,
        'croppedImagePath': finalOcrPath,
        'pureCroppedImagePath': pureOcrPath,
        'previewPath': previewPath,
        'imageWidth': origW.toDouble(),
        'imageHeight': origH.toDouble(),
        'boxX': finalX.toDouble(),
        'boxY': finalY.toDouble(),
        'boxWidth': finalW.toDouble(),
        'boxHeight': finalH.toDouble(),
        'confidence': confidence,
        // --- DATA WAKTU UNTUK JURNAL ---
        'waktuPraPemrosesan': waktuPraPemrosesan,
        'waktuInferensi': waktuInferensi,
        'waktuCrop': waktuPascaPemrosesan,
        'waktuTotalYolo': totalWaktu,
      };
    } catch (e) {
      debugPrint("🤖 Error saat proses crop di YoloDetector: $e");
      return null;
    }
  }

  img.Image _letterboxImage(img.Image inputImage, int targetSize) {
    double scale = targetSize / (inputImage.width > inputImage.height ? inputImage.width : inputImage.height);
    int newWidth = (inputImage.width * scale).round();
    int newHeight = (inputImage.height * scale).round();
    img.Image resizedImage = img.copyResize(inputImage, width: newWidth, height: newHeight);
    img.Image canvas = img.Image(width: targetSize, height: targetSize);
    img.fill(canvas, color: img.ColorRgb8(114, 114, 114));
    img.compositeImage(canvas, resizedImage, dstX: ((targetSize - newWidth) / 2).round(), dstY: ((targetSize - newHeight) / 2).round());
    return canvas;
  }
}