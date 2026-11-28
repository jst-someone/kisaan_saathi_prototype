import 'package:flutter/material.dart';
import 'screens/voice_home_screen.dart';
import 'theme/app_colors.dart';

void main() {
  runApp(const KisaanSaathiPrototypeApp());
}

class KisaanSaathiPrototypeApp extends StatelessWidget {
  const KisaanSaathiPrototypeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kisaan Saathi — Voice Prototype',
      debugShowCheckedModeBanner: false,
      theme: buildKisaanTheme(),
      home: const VoiceHomeScreen(),
    );
  }
}
