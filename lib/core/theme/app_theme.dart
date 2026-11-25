import 'package:flutter/material.dart';
import 'hud_colors.dart';

class AppTheme {
  static ThemeData get darkTheme => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.darkLevel0,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.brandPrimary,
          secondary: AppColors.brandSecondary,
          surface: AppColors.darkLevel1,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.darkButtonPrimaryBg,
            foregroundColor: AppColors.darkButtonPrimaryFg,
            disabledBackgroundColor: AppColors.darkButtonDisabledBg,
            disabledForegroundColor: AppColors.darkButtonDisabledFg,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.darkButtonSecondaryFg,
            side: const BorderSide(color: AppColors.darkButtonBorder),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: AppColors.brandSecondary,
          ),
        ),
      );

  static ThemeData get lightTheme => ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: AppColors.lightLevel0,
        colorScheme: const ColorScheme.light(
          primary: AppColors.brandPrimary,
          secondary: AppColors.brandSecondary,
          surface: AppColors.lightLevel1,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.lightButtonPrimaryBg,
            foregroundColor: AppColors.lightButtonPrimaryFg,
            disabledBackgroundColor: AppColors.lightButtonDisabledBg,
            disabledForegroundColor: AppColors.lightButtonDisabledFg,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.lightButtonSecondaryFg,
            side: const BorderSide(color: AppColors.lightButtonBorder),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: AppColors.brandPrimary,
          ),
        ),
      );
}