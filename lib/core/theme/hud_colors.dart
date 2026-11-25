import 'package:flutter/material.dart';

class AppColors {
  // DARK MODE (default)
  static const Color darkLevelMinus1 = Color(0xFF05070B);
  static const Color darkLevel0 = Color(0xFF000000);
  static const Color darkLevel1 = Color(0xFF161B26);
  static const Color darkLevel2 = Color(0xFF1E293B);
  static const Color darkLevel3 = Color(0xFF283548);

  // LIGHT MODE
  static const Color lightLevelMinus1 = Color(0xFFE2E8F0);
  static const Color lightLevel0 = Color(0xFFF8FAFC);
  static const Color lightLevel1 = Color(0xFFFFFFFF);
  static const Color lightLevel2 = Color(0xFFF1F5F9);
  static const Color lightLevel3 = Color(0xFFFFFFFF);

  // ACCENTS (buttons, tabs, chart lines)
  static const Color brandPrimary = Color(0xFF6366F1);
  static const Color brandSecondary = Color(0xFF818CF8);

  // BUTTON TOKENS — DARK MODE
  static const Color darkButtonPrimaryBg = brandPrimary;
  static const Color darkButtonPrimaryFg = Color(0xFFFFFFFF);
  static const Color darkButtonSecondaryBg = darkLevel2;
  static const Color darkButtonSecondaryFg = Color(0xFFF8FAFC);
  static const Color darkButtonBorder = Color(0xFF334155);
  static const Color darkButtonDisabledBg = Color(0xFF1E293B);
  static const Color darkButtonDisabledFg = Color(0xFF64748B);

  // BUTTON TOKENS — LIGHT MODE
  static const Color lightButtonPrimaryBg = brandPrimary;
  static const Color lightButtonPrimaryFg = Color(0xFFFFFFFF);
  static const Color lightButtonSecondaryBg = lightLevel2;
  static const Color lightButtonSecondaryFg = Color(0xFF0F172A);
  static const Color lightButtonBorder = Color(0xFFCBD5E1);
  static const Color lightButtonDisabledBg = Color(0xFFE2E8F0);
  static const Color lightButtonDisabledFg = Color(0xFF94A3B8);

  // TELEMETRY & PACING STATES (reserved for live speech feedback)
  static const Color paceSlowBlue = Color(0xFF38BDF8); // < 110 WPM (Dragging)
  static const Color paceTargetGreen = Color(0xFF22C55E); // 130–155 WPM & Intentional Pause
  static const Color paceRushRed = Color(0xFFEF4444); // > 170 WPM (Rushing Alert)
}
