import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';

class CameraInfoSheet {
  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      isScrollControlled: true,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40, height: 5,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, color: AppColors.dustyOrchid, size: 26),
                    const SizedBox(width: 12),
                    Text(
                      "Panduan Memindai",
                      style: AppTextStyles.heading2.copyWith(fontSize: 20, color: AppColors.dustyOrchid),
                    ),
                  ],
                ),
                const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Divider(height: 1, thickness: 1)),
                _buildInfoStep(
                  icon: Icons.camera_alt_outlined,
                  text: "Arahkan kamera tepat pada teks tanggal kedaluwarsa produk.",
                ),
                _buildInfoStep(
                  icon: Icons.ads_click_rounded,
                  text: "Ketuk (tap) layar pada tulisan agar fokus terkunci & gambar tajam.",
                ),
                _buildInfoStep(
                  icon: Icons.circle_outlined,
                  text: "Tekan tombol hitam besar di bawah untuk mengambil foto.",
                ),
                _buildInfoStep(
                  icon: Icons.psychology_outlined,
                  text: "Sistem akan otomatis menganalisis dan memotong area tanggal.",
                ),

                // --- INFORMASI FORMAT NUMERIK SINGKAT ---
                _buildInfoStep(
                  icon: Icons.pin_outlined,
                  text: "Camera AI hanya mendeteksi format angka/numerik (Contoh: 27/06/2026 atau 12/26).",
                ),

                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.dustyOrchid,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 2,
                    ),
                    child: Text(
                      "Mengerti",
                      style: AppTextStyles.buttonText.copyWith(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _buildInfoStep({required IconData icon, required String text}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.dustyOrchid.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.dustyOrchid, size: 20),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2.0),
              child: Text(
                text,
                style: AppTextStyles.bodyText.copyWith(color: Colors.black87, fontSize: 14, height: 1.4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}