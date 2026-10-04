import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppTextStyles {
  // 1. Judul Besar (Heading 1) - Menggunakan font lokal 'Poppins'
  static TextStyle heading1 = const TextStyle(
    fontFamily: 'Poppins',
    fontSize: 24,
    fontWeight: FontWeight.bold,
    color: AppColors.darkGreen,
  );

  // 2. Sub-Judul (Heading 2)
  static TextStyle heading2 = const TextStyle(
    fontFamily: 'Poppins',
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: AppColors.darkGreen,
  );

  // 3. Teks Paragraf (Body Text)
  static TextStyle bodyText = const TextStyle(
    fontFamily: 'Poppins',
    fontSize: 14,
    fontWeight: FontWeight.normal,
    color: AppColors.black,
  );

  // 4. Teks Tombol (Button Text)
  static TextStyle buttonText = const TextStyle(
    fontFamily: 'Poppins',
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: AppColors.white,
  );

  // 5. Teks Kecil (Caption/Label)
  static TextStyle caption = const TextStyle(
    fontFamily: 'Poppins',
    fontSize: 12,
    fontWeight: FontWeight.normal,
    color: AppColors.brownFont,
  );
}