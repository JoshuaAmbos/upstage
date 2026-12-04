import 'package:flutter/material.dart';
import 'hud_colors.dart';

class AppTheme {
  static OutlineInputBorder _inputBorder(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  static ThemeData _buildTheme({
    required Brightness brightness,
    required Color scaffoldBackgroundColor,
    required ColorScheme colorScheme,
    required Color primaryButtonBg,
    required Color primaryButtonFg,
    required Color disabledButtonBg,
    required Color disabledButtonFg,
    required Color secondaryButtonFg,
    required Color secondaryButtonBorder,
    required Color textButtonFg,
    required UpstageColors colorsExtension,
  }) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: scaffoldBackgroundColor,
      colorScheme: colorScheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
      extensions: [colorsExtension],
      cardTheme: CardThemeData(
        color: colorsExtension.surfaceLevel1,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colorsExtension.inputBorder,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorsExtension.surfaceLevel1,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: TextStyle(
          fontSize: 15,
          color: colorsExtension.textHint,
        ),
        errorStyle: TextStyle(
          color: colorsExtension.paceRush,
        ),
        border: _inputBorder(colorsExtension.inputBorder),
        enabledBorder: _inputBorder(colorsExtension.inputBorder),
        focusedBorder: _inputBorder(colorsExtension.brandPrimary, width: 1.5),
        errorBorder: _inputBorder(colorsExtension.paceRush),
        focusedErrorBorder: _inputBorder(colorsExtension.paceRush, width: 1.5),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryButtonBg,
          foregroundColor: primaryButtonFg,
          disabledBackgroundColor: disabledButtonBg,
          disabledForegroundColor: disabledButtonFg,
          elevation: 0,
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: secondaryButtonFg,
          side: BorderSide(color: secondaryButtonBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: textButtonFg,
        ),
      ),
    );
  }

  static ThemeData get darkTheme => _buildTheme(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.darkLevel0,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.brandPrimary,
          secondary: AppColors.brandSecondary,
          surface: AppColors.darkLevel1,
          error: AppColors.paceRushRed,
        ),
        primaryButtonBg: AppColors.darkButtonPrimaryBg,
        primaryButtonFg: AppColors.darkButtonPrimaryFg,
        disabledButtonBg: AppColors.darkButtonDisabledBg,
        disabledButtonFg: AppColors.darkButtonDisabledFg,
        secondaryButtonFg: AppColors.darkButtonSecondaryFg,
        secondaryButtonBorder: AppColors.darkButtonBorder,
        textButtonFg: AppColors.brandSecondary,
        colorsExtension: UpstageColors.dark,
      );

  static ThemeData get lightTheme => _buildTheme(
        brightness: Brightness.light,
        scaffoldBackgroundColor: AppColors.lightLevel0,
        colorScheme: const ColorScheme.light(
          primary: AppColors.brandPrimary,
          secondary: AppColors.brandSecondary,
          surface: AppColors.lightLevel1,
          error: AppColors.paceRushRed,
        ),
        primaryButtonBg: AppColors.lightButtonPrimaryBg,
        primaryButtonFg: AppColors.lightButtonPrimaryFg,
        disabledButtonBg: AppColors.lightButtonDisabledBg,
        disabledButtonFg: AppColors.lightButtonDisabledFg,
        secondaryButtonFg: AppColors.lightButtonSecondaryFg,
        secondaryButtonBorder: AppColors.lightButtonBorder,
        textButtonFg: AppColors.brandPrimary,
        colorsExtension: UpstageColors.light,
      );
}