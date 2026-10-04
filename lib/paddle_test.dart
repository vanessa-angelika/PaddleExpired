import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_paddle_ocr/flutter_paddle_ocr.dart';
import 'package:path_provider/path_provider.dart';

class PaddleTestPage extends StatefulWidget {
  const PaddleTestPage({super.key});

  @override
  State<PaddleTestPage> createState() => _PaddleTestPageState();
}

class _PaddleTestPageState extends State<PaddleTestPage> {
  PaddleOcr? _ocr;
  String status = 'Belum dijalankan';

  Future<String> _copyAsset(String assetPath) async {
    final dir = await getApplicationSupportDirectory();
    final fileName = assetPath.split('/').last;
    final file = File('${dir.path}/$fileName');

    if (!await file.exists()) {
      final data = await rootBundle.load(assetPath);
      await file.writeAsBytes(
        data.buffer.asUint8List(),
        flush: true,
      );
    }

    return file.path;
  }

  Future<void> _initOcr() async {
    setState(() {
      status = 'Memuat model...';
    });

    final detPath =
    await _copyAsset('assets/models/paddle_ocr/det_db.nb');

    final recPath =
    await _copyAsset('assets/models/paddle_ocr/rec_crnn.nb');

    final dictPath =
    await _copyAsset('assets/models/paddle_ocr/ppocr_keys_v1.txt');

    final source = ModelSource.filePaths(
      det: detPath,
      rec: recPath,
      dict: dictPath,
    );

    _ocr = await PaddleOcr.create(source: source);

    setState(() {
      status = 'Model berhasil dimuat';
    });
  }

  @override
  void dispose() {
    _ocr?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PaddleOCR Test'),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(status),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _initOcr,
              child: const Text('Load PaddleOCR'),
            ),
          ],
        ),
      ),
    );
  }
}