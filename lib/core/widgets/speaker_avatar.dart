import 'dart:io';
import 'package:flutter/material.dart';
import '../models/user_avatar.dart';
import '../theme/hud_colors.dart';

class SpeakerAvatar extends StatelessWidget {
  final UserAvatar avatar;
  final String fallbackInitial;
  final double radius;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final double borderWidth;
  final bool showEditBadge;
  final Color? badgeBackgroundColor;
  final Color? badgeIconColor;

  const SpeakerAvatar({
    super.key,
    required this.avatar,
    required this.fallbackInitial,
    this.radius = 24,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.borderWidth = 0,
    this.showEditBadge = false,
    this.badgeBackgroundColor,
    this.badgeIconColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final double diameter = radius * 2;
    final Color bg = backgroundColor ?? colors.surfaceLevel2;
    final Color fg = foregroundColor ?? colors.textHeading;

    Widget buildFallback() {
      return Container(
        color: bg,
        alignment: Alignment.center,
        child: Text(
          fallbackInitial,
          style: TextStyle(
            fontSize: (radius * 0.78).clamp(12, 34),
            fontWeight: FontWeight.bold,
            color: fg,
          ),
        ),
      );
    }

    Widget content;
    if (avatar.isCustom && avatar.localFilePath != null) {
      final file = File(avatar.localFilePath!);
      if (file.existsSync()) {
        content = Image.file(
          file,
          fit: BoxFit.cover,
          width: diameter,
          height: diameter,
          errorBuilder: (_, _, _) => buildFallback(),
        );
      } else {
        content = buildFallback();
      }
    } else if (avatar.isPreset && avatar.assetPath != null) {
      content = Image.asset(
        avatar.assetPath!,
        fit: BoxFit.cover,
        width: diameter,
        height: diameter,
        errorBuilder: (_, _, _) => buildFallback(),
      );
    } else {
      content = buildFallback();
    }

    final Widget circle = Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        border: borderWidth > 0 && borderColor != null
            ? Border.all(color: borderColor!, width: borderWidth)
            : null,
      ),
      child: ClipOval(
        child: content,
      ),
    );

    if (!showEditBadge) return circle;

    final double badgeSize = (radius * 0.72).clamp(18, 24);
    return SizedBox(
      width: diameter,
      height: diameter,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          circle,
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: badgeSize,
              height: badgeSize,
              decoration: BoxDecoration(
                color: badgeBackgroundColor ?? colors.surfaceLevel1,
                shape: BoxShape.circle,
                border: Border.all(
                  color: borderColor ?? AppColors.brandPrimary,
                  width: 1.5,
                ),
              ),
              child: Icon(
                Icons.camera_alt_rounded,
                size: badgeSize * 0.56,
                color: badgeIconColor ?? AppColors.brandPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
