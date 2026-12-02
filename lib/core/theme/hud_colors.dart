import 'package:flutter/material.dart';

class AppColors {
  static const Color darkLevelMinus1 = Color(0xFF05070B);
  static const Color darkLevel0 = Color(0xFF000000);
  static const Color darkLevel1 = Color(0xFF161B26);
  static const Color darkLevel2 = Color(0xFF1E293B);
  static const Color darkLevel3 = Color(0xFF283548);

  static const Color lightLevelMinus1 = Color(0xFFD8E0E8);
  static const Color lightLevel0 = Color(0xFFEEF2F6);
  static const Color lightLevel1 = Color(0xFFFFFFFF);
  static const Color lightLevel2 = Color(0xFFF1F5F9);
  static const Color lightLevel3 = Color(0xFFFFFFFF);

  static const Color brandPrimary = Color(0xFF4A5ED0);
  static const Color brandSecondary = Color(0xFF6B7CE0);

  static const Color darkButtonPrimaryBg = brandPrimary;
  static const Color darkButtonPrimaryFg = Color(0xFFFFFFFF);
  static const Color darkButtonSecondaryBg = darkLevel2;
  static const Color darkButtonSecondaryFg = Color(0xFFF8FAFC);
  static const Color darkButtonBorder = Color(0xFF334155);
  static const Color darkButtonDisabledBg = Color(0xFF161B26);
  static const Color darkButtonDisabledFg = Color(0xFF64748B);

  static const Color lightButtonPrimaryBg = brandPrimary;
  static const Color lightButtonPrimaryFg = Color(0xFFFFFFFF);
  static const Color lightButtonSecondaryBg = lightLevel2;
  static const Color lightButtonSecondaryFg = Color(0xFF0F172A);
  static const Color lightButtonBorder = Color(0xFFCBD5E1);
  static const Color lightButtonDisabledBg = Color(0xFFE2E8F0);
  static const Color lightButtonDisabledFg = Color(0xFF94A3B8);

  static const Color mutedSlateDark = Color(0xFF94A3B8);
  static const Color darkSlateLight = Color(0xFF334155);
  static const Color textPrimaryDark = Color(0xFFF8FAFC);
  static const Color textPrimaryLight = Color(0xFF0F172A);
  static const Color textSecondaryLight = Color(0xFF1E293B);
  static const Color textLabelDark = Color(0xFFCBD5E1);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate600 = Color(0xFF475569);

  static const Color neutralPlaceholder = Color(0xFFA1A1AA);

  static const Color paceSlowBlue = Color(0xFF38BDF8);
  static const Color paceTargetGreen = Color(0xFF22C55E);
  static const Color paceRushRed = Color(0xFFEF4444);
}

@immutable
class UpstageColors extends ThemeExtension<UpstageColors> {
  final Color surfaceLevel0;
  final Color surfaceLevel1;
  final Color surfaceLevel2;
  final Color textHeading;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textLabel;
  final Color textHint;
  final Color inputBorder;
  final Color stepDotInactive;
  final Color backIcon;
  final Color placeholder;
  final Color brandPrimary;
  final double heroBackdropAlpha;
  final Color paceSlow;
  final Color paceTarget;
  final Color paceRush;

  const UpstageColors({
    required this.surfaceLevel0,
    required this.surfaceLevel1,
    required this.surfaceLevel2,
    required this.textHeading,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textLabel,
    required this.textHint,
    required this.inputBorder,
    required this.stepDotInactive,
    required this.backIcon,
    required this.placeholder,
    required this.brandPrimary,
    required this.heroBackdropAlpha,
    required this.paceSlow,
    required this.paceTarget,
    required this.paceRush,
  });

  static const UpstageColors dark = UpstageColors(
    surfaceLevel0: AppColors.darkLevel0,
    surfaceLevel1: AppColors.darkLevel1,
    surfaceLevel2: AppColors.darkLevel2,
    textHeading: Colors.white,
    textPrimary: AppColors.textPrimaryDark,
    textSecondary: AppColors.mutedSlateDark,
    textMuted: AppColors.mutedSlateDark,
    textLabel: AppColors.textLabelDark,
    textHint: AppColors.mutedSlateDark,
    inputBorder: AppColors.darkButtonBorder,
    stepDotInactive: AppColors.slate600,
    backIcon: AppColors.slate400,
    placeholder: AppColors.darkLevel2,
    brandPrimary: AppColors.brandPrimary,
    heroBackdropAlpha: 0.14,
    paceSlow: AppColors.paceSlowBlue,
    paceTarget: AppColors.paceTargetGreen,
    paceRush: AppColors.paceRushRed,
  );

  static const UpstageColors light = UpstageColors(
    surfaceLevel0: AppColors.lightLevel0,
    surfaceLevel1: AppColors.lightLevel1,
    surfaceLevel2: AppColors.lightLevel2,
    textHeading: AppColors.textPrimaryLight,
    textPrimary: AppColors.textPrimaryLight,
    textSecondary: AppColors.textSecondaryLight,
    textMuted: AppColors.darkSlateLight,
    textLabel: AppColors.textPrimaryLight,
    textHint: AppColors.mutedSlateDark,
    inputBorder: AppColors.lightButtonBorder,
    stepDotInactive: AppColors.lightButtonBorder,
    backIcon: AppColors.slate600,
    placeholder: AppColors.neutralPlaceholder,
    brandPrimary: AppColors.brandPrimary,
    heroBackdropAlpha: 0.10,
    paceSlow: AppColors.paceSlowBlue,
    paceTarget: AppColors.paceTargetGreen,
    paceRush: AppColors.paceRushRed,
  );

  @override
  UpstageColors copyWith({
    Color? surfaceLevel0,
    Color? surfaceLevel1,
    Color? surfaceLevel2,
    Color? textHeading,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? textLabel,
    Color? textHint,
    Color? inputBorder,
    Color? stepDotInactive,
    Color? backIcon,
    Color? placeholder,
    Color? brandPrimary,
    double? heroBackdropAlpha,
    Color? paceSlow,
    Color? paceTarget,
    Color? paceRush,
  }) {
    return UpstageColors(
      surfaceLevel0: surfaceLevel0 ?? this.surfaceLevel0,
      surfaceLevel1: surfaceLevel1 ?? this.surfaceLevel1,
      surfaceLevel2: surfaceLevel2 ?? this.surfaceLevel2,
      textHeading: textHeading ?? this.textHeading,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      textLabel: textLabel ?? this.textLabel,
      textHint: textHint ?? this.textHint,
      inputBorder: inputBorder ?? this.inputBorder,
      stepDotInactive: stepDotInactive ?? this.stepDotInactive,
      backIcon: backIcon ?? this.backIcon,
      placeholder: placeholder ?? this.placeholder,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      heroBackdropAlpha: heroBackdropAlpha ?? this.heroBackdropAlpha,
      paceSlow: paceSlow ?? this.paceSlow,
      paceTarget: paceTarget ?? this.paceTarget,
      paceRush: paceRush ?? this.paceRush,
    );
  }

  @override
  UpstageColors lerp(covariant ThemeExtension<UpstageColors>? other, double t) {
    if (other is! UpstageColors) return this;
    return UpstageColors(
      surfaceLevel0: Color.lerp(surfaceLevel0, other.surfaceLevel0, t)!,
      surfaceLevel1: Color.lerp(surfaceLevel1, other.surfaceLevel1, t)!,
      surfaceLevel2: Color.lerp(surfaceLevel2, other.surfaceLevel2, t)!,
      textHeading: Color.lerp(textHeading, other.textHeading, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textLabel: Color.lerp(textLabel, other.textLabel, t)!,
      textHint: Color.lerp(textHint, other.textHint, t)!,
      inputBorder: Color.lerp(inputBorder, other.inputBorder, t)!,
      stepDotInactive: Color.lerp(stepDotInactive, other.stepDotInactive, t)!,
      backIcon: Color.lerp(backIcon, other.backIcon, t)!,
      placeholder: Color.lerp(placeholder, other.placeholder, t)!,
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t)!,
      heroBackdropAlpha:
          t < 0.5 ? heroBackdropAlpha : other.heroBackdropAlpha,
      paceSlow: Color.lerp(paceSlow, other.paceSlow, t)!,
      paceTarget: Color.lerp(paceTarget, other.paceTarget, t)!,
      paceRush: Color.lerp(paceRush, other.paceRush, t)!,
    );
  }
}

extension UpstageColorsContext on BuildContext {
  UpstageColors get colors {
    final theme = Theme.of(this);
    return theme.extension<UpstageColors>() ??
        (theme.brightness == Brightness.dark
            ? UpstageColors.dark
            : UpstageColors.light);
  }
}

