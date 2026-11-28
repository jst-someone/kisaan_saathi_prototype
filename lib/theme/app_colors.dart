import 'package:flutter/material.dart';

/// Semantic color palette matching the main Kisaan Saathi Flutter application.
abstract class AppColors {
  static const Color primaryDark = Color(0xFF0D2818);
  static const Color primary = Color(0xFF1B8A44);
  static const Color primaryMedium = Color(0xFF22974C);
  static const Color primaryLight = Color(0xFF52B788);
  static const Color primaryAccent = Color(0xFF74C69D);
  static const Color primaryTint = Color(0xFFE5F7EB);

  static const Color harvestGold = Color(0xFFE9C46A);
  static const Color harvestOrange = Color(0xFFF4A261);
  static const Color earthTerracotta = Color(0xFFE76F51);

  static const Color background = Color(0xFFF8FAF8);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFDCEFE3);

  static const Color textPrimary = Color(0xFF0D2818);
  static const Color textSecondary = Color(0xFF566E60);
  static const Color textTertiary = Color(0xFF869E90);
  static const Color textLight = Color(0xFFFFFFFF);

  static const Color success = Color(0xFF16A34A);
  static const Color successBg = Color(0xFFDCFCE7);
  static const Color warning = Color(0xFFD97706);
  static const Color warningBg = Color(0xFFFEF3C7);
  static const Color error = Color(0xFFDC2626);
  static const Color errorBg = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF0284C7);
  static const Color infoBg = Color(0xFFE0F2FE);
}

ThemeData buildKisaanTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: const ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.primary,
      onPrimary: AppColors.textLight,
      primaryContainer: AppColors.primaryTint,
      onPrimaryContainer: AppColors.primaryDark,
      secondary: AppColors.harvestGold,
      onSecondary: AppColors.textPrimary,
      error: AppColors.error,
      onError: AppColors.textLight,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.border, width: 1.2),
      ),
    ),
  );
}
