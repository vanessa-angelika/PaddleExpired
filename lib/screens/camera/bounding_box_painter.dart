import 'package:flutter/material.dart';

class BoundingBoxPainter extends CustomPainter {
  final double boxX, boxY, boxW, boxH;
  final double imgW, imgH;
  final double confidence;

  BoundingBoxPainter({
    required this.boxX, required this.boxY, required this.boxW, required this.boxH, required this.imgW, required this.imgH,
    required this.confidence,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.greenAccent
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final double scaleX = size.width / imgW;
    final double scaleY = size.height / imgH;

    final rect = Rect.fromLTWH(boxX * scaleX, boxY * scaleY, boxW * scaleX, boxH * scaleY);
    canvas.drawRect(rect, paint);

    // MENGUBAH DESIMAL (0.95) MENJADI PERSENTASE (95%)
    final String confText = '${(confidence * 100).toStringAsFixed(0)}%';

    // LABEL TEKS DENGAN PERSENTASE
    const textStyle = TextStyle(color: Colors.black87, fontSize: 10, fontWeight: FontWeight.bold);
    final textSpan = TextSpan(text: ' EXP $confText ', style: textStyle);
    final textPainter = TextPainter(text: textSpan, textDirection: TextDirection.ltr);
    textPainter.layout(minWidth: 0, maxWidth: size.width);

    double textY = (boxY * scaleY) - textPainter.height - 2;
    if (textY < 0) textY = 0; // Mencegah teks terpotong di atas layar

    // Latar belakang label
    final bgRect = Rect.fromLTWH(boxX * scaleX, textY, textPainter.width, textPainter.height);
    final bgPaint = Paint()..color = Colors.greenAccent..style = PaintingStyle.fill;

    canvas.drawRect(bgRect, bgPaint);
    textPainter.paint(canvas, Offset(boxX * scaleX, textY));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}