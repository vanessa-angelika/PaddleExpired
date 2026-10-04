import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
// import 'paddle_test.dart';

// Hanya panggil halaman kamera
import 'screens/camera/camera_screen.dart';

Future<void> main() async {
  // Wajib ada sebelum memanggil fungsi native (kamera)
  WidgetsFlutterBinding.ensureInitialized();

  // Inisialisasi kamera langsung saat aplikasi dibuka
  try {
    cameras = await availableCameras();
  } on CameraException catch (e) {
    debugPrint('Error mendeteksi kamera: ${e.code}, ${e.description}');
  }

  // Langsung jalankan aplikasi
  runApp(const SandboxExpiTrackApp());
}

class SandboxExpiTrackApp extends StatelessWidget {
  const SandboxExpiTrackApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false, // Hilangkan pita tulisan "DEBUG" di pojok kanan atas
      title: 'Sandbox ExpiTrack',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.pink),
        useMaterial3: true,
      ),
      // Langsung tembak ke CameraScreen, tidak ada halaman loading atau dashboard
      home: const CameraScreen(),
    );
  }
}