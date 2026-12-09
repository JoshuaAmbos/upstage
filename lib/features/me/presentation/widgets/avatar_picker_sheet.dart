import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/models/user_avatar.dart';
import '../../../../core/providers/app_preferences_provider.dart';
import '../../../../core/services/avatar_storage_service.dart';
import '../../../../core/theme/hud_colors.dart';
import '../../../../core/widgets/speaker_avatar.dart';

Future<void> showAvatarPickerSheet(
  BuildContext context, {
  required String fallbackInitial,
  UserAvatar? initialAvatar,
  String title = 'Choose Profile Avatar',
  String subtitle = 'Select an Upstage character or upload a custom photo.',
  String emptySubtitle = 'Using your speaker name initial',
  String selectedSubtitle = 'Displayed on your speaker profile',
  Future<void> Function(UserAvatar avatar)? onAvatarChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => AvatarPickerSheet(
      fallbackInitial: fallbackInitial,
      initialAvatar: initialAvatar,
      title: title,
      subtitle: subtitle,
      emptySubtitle: emptySubtitle,
      selectedSubtitle: selectedSubtitle,
      onAvatarChanged: onAvatarChanged,
    ),
  );
}

class AvatarPickerSheet extends ConsumerStatefulWidget {
  static const Key galleryButtonKey = Key('avatar_picker_gallery_button');
  static const Key cameraButtonKey = Key('avatar_picker_camera_button');
  static const Key resetButtonKey = Key('avatar_picker_reset_button');
  static const Key doneButtonKey = Key('avatar_picker_done_button');

  final String fallbackInitial;
  final UserAvatar? initialAvatar;
  final String title;
  final String subtitle;
  final String emptySubtitle;
  final String selectedSubtitle;
  final Future<void> Function(UserAvatar avatar)? onAvatarChanged;

  const AvatarPickerSheet({
    super.key,
    required this.fallbackInitial,
    this.initialAvatar,
    this.title = 'Choose Profile Avatar',
    this.subtitle = 'Select an Upstage character or upload a custom photo.',
    this.emptySubtitle = 'Using your speaker name initial',
    this.selectedSubtitle = 'Displayed on your speaker profile',
    this.onAvatarChanged,
  });

  @override
  ConsumerState<AvatarPickerSheet> createState() => _AvatarPickerSheetState();
}

class _AvatarPickerSheetState extends ConsumerState<AvatarPickerSheet> {
  bool _isUploading = false;
  late UserAvatar _draftAvatar;

  bool get _isScopedCallbackMode => widget.onAvatarChanged != null;

  @override
  void initState() {
    super.initState();
    _draftAvatar = widget.initialAvatar ?? UserAvatar.none;
  }

  Future<void> _applyPreset(String assetPath) async {
    if (_isScopedCallbackMode) {
      final prevLocal = _draftAvatar.localFilePath;
      final next = UserAvatar.preset(assetPath);
      setState(() => _draftAvatar = next);
      if (prevLocal != null) {
        await ref.read(avatarStorageServiceProvider).deleteLocalAvatar(prevLocal);
      }
      await widget.onAvatarChanged!(next);
      return;
    }
    await ref.read(userAvatarProvider.notifier).setPresetAvatar(assetPath);
  }

  Future<void> _applyReset() async {
    if (_isScopedCallbackMode) {
      final prevLocal = _draftAvatar.localFilePath;
      setState(() => _draftAvatar = UserAvatar.none);
      if (prevLocal != null) {
        await ref.read(avatarStorageServiceProvider).deleteLocalAvatar(prevLocal);
      }
      await widget.onAvatarChanged!(UserAvatar.none);
      return;
    }
    await ref.read(userAvatarProvider.notifier).clearAvatar();
  }

  Future<void> _pickCustomImage(ImageSource source) async {
    if (_isUploading) return;
    HapticFeedback.selectionClick();
    setState(() => _isUploading = true);
    try {
      final picker = ref.read(avatarImagePickerProvider);
      final bytes = await picker.pickImage(source);
      if (bytes == null || bytes.isEmpty) {
        if (mounted) setState(() => _isUploading = false);
        return;
      }
      if (_isScopedCallbackMode) {
        final storage = ref.read(avatarStorageServiceProvider);
        final savedPath = await storage.saveAvatarBytes(
          bytes,
          previousLocalPath: _draftAvatar.localFilePath,
        );
        final next = UserAvatar.custom(localFilePath: savedPath);
        if (mounted) {
          setState(() => _draftAvatar = next);
        }
        await widget.onAvatarChanged!(next);
      } else {
        await ref.read(userAvatarProvider.notifier).setCustomAvatarBytes(bytes);
      }
      if (!mounted) return;
      setState(() => _isUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile photo updated.'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to access photo right now. Check permissions.'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final avatar =
        _isScopedCallbackMode ? _draftAvatar : ref.watch(userAvatarProvider);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceLevel1,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: colors.inputBorder)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.surfaceLevel2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.title,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: -0.3,
                                  color: colors.textHeading,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.subtitle,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Icon(
                            Icons.close_rounded,
                            color: colors.textMuted,
                          ),
                          tooltip: 'Close',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildPreviewCard(colors, avatar),
                      const SizedBox(height: 18),
                      Text(
                        'CUSTOM PHOTO',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: colors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _SourceActionTile(
                              buttonKey: AvatarPickerSheet.galleryButtonKey,
                              icon: Icons.photo_library_rounded,
                              label: 'Choose Photo',
                              isLoading: _isUploading,
                              onTap: () => _pickCustomImage(ImageSource.gallery),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _SourceActionTile(
                              buttonKey: AvatarPickerSheet.cameraButtonKey,
                              icon: Icons.camera_alt_rounded,
                              label: 'Take Photo',
                              isLoading: _isUploading,
                              onTap: () => _pickCustomImage(ImageSource.camera),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Text(
                            'UPSTAGE AVATARS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: colors.textMuted,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.brandPrimary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${AppAssets.userAvatars.length}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: colors.brandPrimary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: AppAssets.userAvatars.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                        ),
                        itemBuilder: (context, index) {
                          final assetPath = AppAssets.userAvatars[index];
                          final isSelected = avatar.isPreset &&
                              avatar.assetPath == assetPath;
                          return _PresetAvatarTile(
                            tileKey: ValueKey('avatar_preset_${index + 1}'),
                            assetPath: assetPath,
                            isSelected: isSelected,
                            onTap: () async {
                              HapticFeedback.selectionClick();
                              await _applyPreset(assetPath);
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Avatars by alohe/avatars (github.com/alohe/avatars)',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          key: AvatarPickerSheet.doneButtonKey,
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Done'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewCard(UpstageColors colors, UserAvatar avatar) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceLevel2,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.inputBorder),
      ),
      child: Row(
        children: [
          SpeakerAvatar(
            avatar: avatar,
            fallbackInitial: widget.fallbackInitial,
            radius: 30,
            backgroundColor: AppColors.brandPrimary.withValues(alpha: 0.16),
            foregroundColor: AppColors.brandPrimary,
            borderColor: colors.brandPrimary,
            borderWidth: 2,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  avatar.displayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textHeading,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  avatar.isNone
                      ? widget.emptySubtitle
                      : widget.selectedSubtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (!avatar.isNone) ...[
            const SizedBox(width: 8),
            TextButton(
              key: AvatarPickerSheet.resetButtonKey,
              onPressed: () async {
                HapticFeedback.selectionClick();
                await _applyReset();
              },
              style: TextButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Reset',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: colors.paceRush,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SourceActionTile extends StatelessWidget {
  final Key buttonKey;
  final IconData icon;
  final String label;
  final bool isLoading;
  final VoidCallback onTap;

  const _SourceActionTile({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: colors.surfaceLevel2,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: buttonKey,
        borderRadius: BorderRadius.circular(14),
        onTap: isLoading ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.inputBorder),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(icon, size: 18, color: colors.brandPrimary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: colors.textHeading,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PresetAvatarTile extends StatelessWidget {
  final Key tileKey;
  final String assetPath;
  final bool isSelected;
  final VoidCallback onTap;

  const _PresetAvatarTile({
    required this.tileKey,
    required this.assetPath,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        key: tileKey,
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.all(isSelected ? 3 : 2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.surfaceLevel2,
                border: Border.all(
                  color: isSelected ? colors.brandPrimary : colors.inputBorder,
                  width: isSelected ? 2.5 : 1,
                ),
              ),
              child: ClipOval(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Image.asset(
                    assetPath,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
            if (isSelected)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: colors.brandPrimary,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.surfaceLevel1, width: 2),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
