import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/models/target_profile.dart';
import '../../../../core/models/user_avatar.dart';
import '../../../../core/theme/hud_colors.dart';
import '../../../../core/widgets/pacing_spectrum_bar.dart';
import '../../../../core/widgets/speaker_avatar.dart';
import '../../../me/presentation/widgets/avatar_picker_sheet.dart';
import '../../domain/speech_profile.dart';
import '../providers/profile_providers.dart';

Future<SpeechProfile?> showProfileEditorSheet(
  BuildContext context, {
  SpeechProfile? initialProfile,
}) {
  return showModalBottomSheet<SpeechProfile>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ProfileEditorSheet(initialProfile: initialProfile),
  );
}

class _QuickFillPreset {
  final String label;
  final int minWpm;
  final int maxWpm;
  final int rushThreshold;
  final int durationMinutes;

  const _QuickFillPreset({
    required this.label,
    required this.minWpm,
    required this.maxWpm,
    required this.rushThreshold,
    required this.durationMinutes,
  });
}

class ProfileEditorSheet extends ConsumerStatefulWidget {
  static const Key titleFieldKey = Key('profile_editor_title_field');
  static const Key minWpmFieldKey = Key('profile_editor_min_wpm_field');
  static const Key maxWpmFieldKey = Key('profile_editor_max_wpm_field');
  static const Key rushFieldKey = Key('profile_editor_rush_field');
  static const Key durationFieldKey = Key('profile_editor_duration_field');
  static const Key durationToggleKey = Key('profile_editor_duration_toggle');
  static const Key setActiveSwitchKey = Key('profile_editor_set_active_switch');
  static const Key badgePickerButtonKey = Key('profile_editor_badge_button');
  static const Key submitButtonKey = Key('profile_editor_submit_button');

  static const List<_QuickFillPreset> _quickFillPresets = [
    _QuickFillPreset(
      label: 'Thesis Defense',
      minWpm: 130,
      maxWpm: 155,
      rushThreshold: 170,
      durationMinutes: 10,
    ),
    _QuickFillPreset(
      label: '5-Min Pitch',
      minWpm: 145,
      maxWpm: 165,
      rushThreshold: 180,
      durationMinutes: 5,
    ),
    _QuickFillPreset(
      label: 'Debate Round',
      minWpm: 120,
      maxWpm: 140,
      rushThreshold: 160,
      durationMinutes: 7,
    ),
    _QuickFillPreset(
      label: 'Freestyle Practice',
      minWpm: 130,
      maxWpm: 155,
      rushThreshold: 170,
      durationMinutes: 0,
    ),
  ];

  final SpeechProfile? initialProfile;

  const ProfileEditorSheet({
    super.key,
    this.initialProfile,
  });

  bool get isEditing => initialProfile != null;

  @override
  ConsumerState<ProfileEditorSheet> createState() => _ProfileEditorSheetState();
}

class _ProfileEditorSheetState extends ConsumerState<ProfileEditorSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _minWpmController;
  late final TextEditingController _maxWpmController;
  late final TextEditingController _rushController;
  late final TextEditingController _durationController;

  late bool _hasTargetDuration;
  late bool _setAsActive;
  late UserAvatar _draftAvatar;
  bool _hasAttemptedSave = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialProfile;
    _draftAvatar = initial?.resolvedAvatar ?? UserAvatar.none;
    _hasTargetDuration = initial == null || !initial.isOpenEnded;
    _titleController = TextEditingController(text: initial?.title ?? '');
    _minWpmController = TextEditingController(
      text: (initial?.minWpm ?? 130).toString(),
    );
    _maxWpmController = TextEditingController(
      text: (initial?.maxWpm ?? 155).toString(),
    );
    _rushController = TextEditingController(
      text: (initial?.rushThreshold ?? 170).toString(),
    );
    _durationController = TextEditingController(
      text: ((initial != null && !initial.isOpenEnded)
              ? initial.durationMinutes
              : 10)
          .toString(),
    );
    _setAsActive = initial?.isActive ?? true;

    _minWpmController.addListener(_onSpectrumTextChanged);
    _maxWpmController.addListener(_onSpectrumTextChanged);
    _rushController.addListener(_onSpectrumTextChanged);
    _durationController.addListener(_onSpectrumTextChanged);
  }

  @override
  void dispose() {
    _minWpmController.removeListener(_onSpectrumTextChanged);
    _maxWpmController.removeListener(_onSpectrumTextChanged);
    _rushController.removeListener(_onSpectrumTextChanged);
    _durationController.removeListener(_onSpectrumTextChanged);
    _titleController.dispose();
    _minWpmController.dispose();
    _maxWpmController.dispose();
    _rushController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  void _onSpectrumTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  int get _previewMinWpm =>
      (int.tryParse(_minWpmController.text.trim()) ?? 130).clamp(80, 200);

  int get _previewMaxWpm {
    final parsed = int.tryParse(_maxWpmController.text.trim()) ?? 155;
    final clamped = parsed.clamp(90, 220);
    return clamped > _previewMinWpm ? clamped : (_previewMinWpm + 5).clamp(90, 220);
  }

  int get _previewRushWpm {
    final parsed = int.tryParse(_rushController.text.trim()) ?? 170;
    final clamped = parsed.clamp(110, 250);
    return clamped > _previewMaxWpm ? clamped : (_previewMaxWpm + 5).clamp(110, 250);
  }

  int get _previewDurationMinutes =>
      (int.tryParse(_durationController.text.trim()) ?? 10).clamp(1, 60);

  void _applyQuickFillPreset(_QuickFillPreset preset) {
    HapticFeedback.selectionClick();
    final currentTitle = _titleController.text.trim();
    final matchesPresetOrEmpty = currentTitle.isEmpty ||
        ProfileEditorSheet._quickFillPresets.any(
          (p) => p.label.toLowerCase() == currentTitle.toLowerCase(),
        );
    if (matchesPresetOrEmpty) {
      _titleController.text = preset.label;
    }
    _minWpmController.text = preset.minWpm.toString();
    _maxWpmController.text = preset.maxWpm.toString();
    _rushController.text = preset.rushThreshold.toString();
    if (preset.durationMinutes <= 0) {
      _hasTargetDuration = false;
    } else {
      _hasTargetDuration = true;
      _durationController.text = preset.durationMinutes.toString();
    }
    setState(() {});
  }

  void _setMinWpm(int nextMin) {
    HapticFeedback.selectionClick();
    final minVal = nextMin.clamp(80, 200);
    _minWpmController.text = minVal.toString();
    if (_previewMaxWpm <= minVal) {
      final nextMax = (minVal + 5).clamp(90, 220);
      _maxWpmController.text = nextMax.toString();
      if (_previewRushWpm <= nextMax) {
        _rushController.text = (nextMax + 5).clamp(110, 250).toString();
      }
    }
  }

  void _setMaxWpm(int nextMax) {
    HapticFeedback.selectionClick();
    final minAllowed = (_previewMinWpm + 5).clamp(90, 220);
    final maxVal = nextMax.clamp(minAllowed, 220);
    _maxWpmController.text = maxVal.toString();
    if (_previewRushWpm <= maxVal) {
      _rushController.text = (maxVal + 5).clamp(110, 250).toString();
    }
  }

  void _setRushWpm(int nextRush) {
    HapticFeedback.selectionClick();
    final minAllowed = (_previewMaxWpm + 5).clamp(110, 250);
    final rushVal = nextRush.clamp(minAllowed, 250);
    _rushController.text = rushVal.toString();
  }

  String? _validatePositiveInt(
    String? value, {
    int maxAllowed = 400,
    String message = 'Enter > 0',
  }) {
    final parsed = int.tryParse(value?.trim() ?? '');
    if (parsed == null || parsed <= 0) return message;
    if (parsed > maxAllowed) return 'Max $maxAllowed';
    return null;
  }

  String? _validateMinWpm(String? value) {
    return _validatePositiveInt(value, maxAllowed: 300);
  }

  String? _validateMaxWpm(String? value) {
    final base = _validatePositiveInt(value, maxAllowed: 350);
    if (base != null) return base;
    final max = int.parse(value!.trim());
    final min = int.tryParse(_minWpmController.text.trim());
    if (min != null && max <= min) {
      return 'Must be > Min';
    }
    return null;
  }

  String? _validateRushWpm(String? value) {
    final base = _validatePositiveInt(value, maxAllowed: 400);
    if (base != null) return base;
    final rush = int.parse(value!.trim());
    final max = int.tryParse(_maxWpmController.text.trim());
    if (max != null && rush <= max) {
      return 'Must be > Max';
    }
    return null;
  }

  String? _validateDuration(String? value) {
    if (!_hasTargetDuration) return null;
    return _validatePositiveInt(value, maxAllowed: 240);
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    if (!_hasAttemptedSave) {
      setState(() => _hasAttemptedSave = true);
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    FocusScope.of(context).unfocus();

    final title = _titleController.text.trim();
    final minWpm = int.parse(_minWpmController.text.trim());
    final maxWpm = int.parse(_maxWpmController.text.trim());
    final rushThreshold = int.parse(_rushController.text.trim());
    final durationMinutes = _hasTargetDuration
        ? int.parse(_durationController.text.trim())
        : 0;

    try {
      final notifier = ref.read(activeProfileProvider.notifier);
      late final SpeechProfile saved;

      if (widget.isEditing) {
        final initial = widget.initialProfile!;
        final updatedDraft = initial.copyWith(
          title: title,
          minWpm: minWpm,
          maxWpm: maxWpm,
          rushThreshold: rushThreshold,
          targetDurationSeconds: durationMinutes * 60,
          avatarRef: _draftAvatar.isNone ? null : _draftAvatar.toSyncString(),
          localImagePath:
              _draftAvatar.isCustom ? _draftAvatar.localFilePath : null,
          clearAvatar: _draftAvatar.isNone,
        );
        saved = await notifier.updateProfile(
          updatedDraft,
          setActive: initial.isActive ? true : (_setAsActive ? true : null),
        );
      } else {
        saved = await notifier.createProfile(
          TargetProfile(
            title: title,
            minWpm: minWpm,
            maxWpm: maxWpm,
            rushThreshold: rushThreshold,
            durationMinutes: durationMinutes,
          ),
          setActive: _setAsActive,
          avatarRef: _draftAvatar.isNone ? null : _draftAvatar.toSyncString(),
          localImagePath:
              _draftAvatar.isCustom ? _draftAvatar.localFilePath : null,
        );
      }

      if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppColors.darkLevel3 : AppColors.lightLevel3;
    final profilesAsync = ref.watch(profilesListProvider);
    final existingProfiles = profilesAsync.value ?? const <SpeechProfile>[];
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final bool lockedActive = widget.initialProfile?.isActive ?? false;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: Container(
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            child: Form(
              key: _formKey,
              autovalidateMode: _hasAttemptedSave
                  ? AutovalidateMode.onUserInteraction
                  : AutovalidateMode.disabled,
              child: Column(
                mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.isEditing
                                  ? 'Edit Speech Profile'
                                  : 'New Speech Profile',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.3,
                                color: colors.textHeading,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.isEditing
                                  ? 'Adjust target cadence, rush threshold, or duration goal.'
                                  : 'Choose a quick-fill preset or customize your pace targets.',
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.35,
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
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  if (!widget.isEditing) ...[
                    const SizedBox(height: 16),
                    Text(
                      'QUICK-FILL PRESETS',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: colors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: ProfileEditorSheet._quickFillPresets
                          .map((preset) {
                        return ActionChip(
                          backgroundColor: colors.surfaceLevel2,
                          side: BorderSide.none,
                          label: Text(
                            preset.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                          onPressed: () => _applyQuickFillPreset(preset),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _buildProfileBadgePicker(colors),
                  const SizedBox(height: 14),
                  _EditorLabeledField(
                    label: 'Profile Title',
                    child: TextFormField(
                      key: ProfileEditorSheet.titleFieldKey,
                      controller: _titleController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      style: TextStyle(fontSize: 15, color: colors.textPrimary),
                      cursorColor: colors.brandPrimary,
                      decoration: InputDecoration(
                        fillColor: colors.surfaceLevel2,
                        hintText: 'e.g. Keynote Practice',
                      ),
                      validator: (value) {
                        final trimmed = value?.trim() ?? '';
                        if (trimmed.isEmpty) {
                          return 'Please enter a profile title.';
                        }
                        final duplicate = existingProfiles.any(
                          (p) =>
                              p.id != widget.initialProfile?.id &&
                              p.title.trim().toLowerCase() ==
                                  trimmed.toLowerCase(),
                        );
                        if (duplicate) {
                          return 'A profile with this title already exists.';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildThreeZonePacingCard(colors),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceLevel2,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Set Target Duration',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _hasTargetDuration
                                        ? 'Timed Goal ($_previewDurationMinutes min)'
                                        : 'Open-Ended / No Limit',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: colors.textMuted,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              key: ProfileEditorSheet.durationToggleKey,
                              value: _hasTargetDuration,
                              activeTrackColor: colors.brandPrimary,
                              onChanged: (value) {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _hasTargetDuration = value;
                                  if (value &&
                                      (int.tryParse(
                                                _durationController.text.trim(),
                                              ) ??
                                              0) <=
                                          0) {
                                    _durationController.text = '10';
                                  }
                                });
                              },
                            ),
                          ],
                        ),
                        if (_hasTargetDuration) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    activeTrackColor: colors.brandPrimary,
                                    inactiveTrackColor: colors.surfaceLevel1,
                                    thumbColor: colors.brandPrimary,
                                    trackHeight: 4,
                                  ),
                                  child: Slider(
                                    value: _previewDurationMinutes.toDouble(),
                                    min: 1,
                                    max: 60,
                                    divisions: 59,
                                    onChanged: (v) {
                                      HapticFeedback.selectionClick();
                                      _durationController.text =
                                          v.round().toString();
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 72,
                                child: _buildNumberField(
                                  fieldKey: ProfileEditorSheet.durationFieldKey,
                                  controller: _durationController,
                                  colors: colors,
                                  hint: '10',
                                  action: TextInputAction.done,
                                  suppressInlineErrorText: true,
                                  onSubmitted: (_) => _handleSave(),
                                  validator: _validateDuration,
                                ),
                              ),
                            ],
                          ),
                          if (_hasAttemptedSave &&
                              _validateDuration(_durationController.text) !=
                                  null) ...[
                            const SizedBox(height: 6),
                            _ValidationMessageRow(
                              message:
                                  _validateDuration(_durationController.text)!,
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  if (!lockedActive) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceLevel2,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Set as active profile',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          Switch.adaptive(
                            key: ProfileEditorSheet.setActiveSwitchKey,
                            value: _setAsActive,
                            activeTrackColor: colors.brandPrimary,
                            onChanged: (value) {
                              setState(() => _setAsActive = value);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      key: ProfileEditorSheet.submitButtonKey,
                      onPressed: _isSaving ? null : _handleSave,
                      child: const Text('Save Profile'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton(
                      onPressed:
                          _isSaving ? null : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openBadgePicker() async {
    HapticFeedback.selectionClick();
    final titleText = _titleController.text.trim();
    final initialChar = titleText.isNotEmpty
        ? titleText.characters.first.toUpperCase()
        : 'P';
    await showAvatarPickerSheet(
      context,
      fallbackInitial: initialChar,
      initialAvatar: _draftAvatar,
      title: 'Profile Badge',
      subtitle: 'Pick a preset icon or upload a slide/topic cover image.',
      emptySubtitle: 'No badge selected',
      selectedSubtitle: 'Shown on your saved profile card',
      onAvatarChanged: (next) async {
        if (mounted) {
          setState(() => _draftAvatar = next);
        }
      },
    );
  }

  Widget _buildProfileBadgePicker(UpstageColors colors) {
    return Material(
      color: colors.surfaceLevel2,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: ProfileEditorSheet.badgePickerButtonKey,
        borderRadius: BorderRadius.circular(14),
        onTap: _openBadgePicker,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              _draftAvatar.isNone
                  ? Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colors.surfaceLevel1,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.inputBorder),
                      ),
                      child: Icon(
                        Icons.add_photo_alternate_rounded,
                        size: 19,
                        color: colors.brandPrimary,
                      ),
                    )
                  : SpeakerAvatar(
                      avatar: _draftAvatar,
                      fallbackInitial: 'P',
                      radius: 20,
                      borderColor: colors.brandPrimary,
                      borderWidth: 1.5,
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Profile Badge',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: colors.textHeading,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _draftAvatar.isNone
                          ? 'Optional avatar or slide cover'
                          : _draftAvatar.displayLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _draftAvatar.isNone ? 'Choose' : 'Change',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: colors.brandPrimary,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: colors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThreeZonePacingCard(UpstageColors colors) {
    final String? minError =
        _hasAttemptedSave ? _validateMinWpm(_minWpmController.text) : null;
    final String? maxError =
        _hasAttemptedSave ? _validateMaxWpm(_maxWpmController.text) : null;
    final String? rushError =
        _hasAttemptedSave ? _validateRushWpm(_rushController.text) : null;
    final bool hasZoneErrors =
        minError != null || maxError != null || rushError != null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceLevel2,
        borderRadius: BorderRadius.circular(14),
        border: hasZoneErrors
            ? Border.all(color: colors.paceRush.withValues(alpha: 0.65))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '3-ZONE PACING',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: colors.textMuted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  hasZoneErrors
                      ? 'Fix pace bounds'
                      : '$_previewMinWpm–$_previewMaxWpm WPM • Rush >$_previewRushWpm',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: hasZoneErrors ? colors.paceRush : colors.paceTarget,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          PacingSpectrumBar(
            minWpm: _previewMinWpm,
            maxWpm: _previewMaxWpm,
            rushThreshold: _previewRushWpm,
            height: 8,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _ZoneLegendChip(
                color: colors.paceSlow,
                label: 'Slow <$_previewMinWpm',
              ),
              _ZoneLegendChip(
                color: colors.paceTarget,
                label: 'Target $_previewMinWpm–$_previewMaxWpm',
              ),
              _ZoneLegendChip(
                color: colors.paceRush,
                label: 'Rush >$_previewRushWpm',
              ),
            ],
          ),
          const SizedBox(height: 12),
          _PacingZoneControlRow(
            label: 'Min WPM',
            sliderValue: _previewMinWpm.toDouble(),
            min: 80,
            max: 200,
            accentColor: colors.paceSlow,
            onSliderChanged: (v) => _setMinWpm(v.round()),
            field: _buildNumberField(
              fieldKey: ProfileEditorSheet.minWpmFieldKey,
              controller: _minWpmController,
              colors: colors,
              hint: '130',
              suppressInlineErrorText: true,
              validator: _validateMinWpm,
            ),
            errorText: minError,
          ),
          const SizedBox(height: 8),
          _PacingZoneControlRow(
            label: 'Max WPM',
            sliderValue: _previewMaxWpm.toDouble(),
            min: 90,
            max: 220,
            accentColor: colors.paceTarget,
            onSliderChanged: (v) => _setMaxWpm(v.round()),
            field: _buildNumberField(
              fieldKey: ProfileEditorSheet.maxWpmFieldKey,
              controller: _maxWpmController,
              colors: colors,
              hint: '155',
              suppressInlineErrorText: true,
              validator: _validateMaxWpm,
            ),
            errorText: maxError,
          ),
          const SizedBox(height: 8),
          _PacingZoneControlRow(
            label: 'Rush Limit',
            sliderValue: _previewRushWpm.toDouble(),
            min: 110,
            max: 250,
            accentColor: colors.paceRush,
            onSliderChanged: (v) => _setRushWpm(v.round()),
            field: _buildNumberField(
              fieldKey: ProfileEditorSheet.rushFieldKey,
              controller: _rushController,
              colors: colors,
              hint: '170',
              suppressInlineErrorText: true,
              validator: _validateRushWpm,
            ),
            errorText: rushError,
          ),
        ],
      ),
    );
  }

  Widget _buildNumberField({
    required Key fieldKey,
    required TextEditingController controller,
    required UpstageColors colors,
    required String hint,
    required FormFieldValidator<String> validator,
    TextInputAction action = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
    bool suppressInlineErrorText = false,
  }) {
    if (!suppressInlineErrorText) {
      return TextFormField(
        key: fieldKey,
        controller: controller,
        keyboardType: TextInputType.number,
        textInputAction: action,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: TextStyle(
          fontSize: 15,
          color: colors.textPrimary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        cursorColor: colors.brandPrimary,
        decoration: InputDecoration(
          fillColor: colors.surfaceLevel1,
          hintText: hint,
          errorMaxLines: 2,
        ),
        validator: validator,
        onFieldSubmitted: onSubmitted,
      );
    }

    return FormField<String>(
      initialValue: controller.text,
      validator: (_) => validator(controller.text),
      builder: (fieldState) {
        final bool hasError =
            _hasAttemptedSave && validator(controller.text) != null;
        final OutlineInputBorder normalBorder = OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: hasError ? colors.paceRush : colors.inputBorder,
          ),
        );
        final OutlineInputBorder activeBorder = OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: hasError ? colors.paceRush : colors.brandPrimary,
            width: 1.5,
          ),
        );

        return TextField(
          key: fieldKey,
          controller: controller,
          keyboardType: TextInputType.number,
          textInputAction: action,
          textAlign: TextAlign.center,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: colors.textPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          cursorColor: colors.brandPrimary,
          decoration: InputDecoration(
            fillColor: colors.surfaceLevel1,
            hintText: hint,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            border: normalBorder,
            enabledBorder: normalBorder,
            focusedBorder: activeBorder,
          ),
          onChanged: (value) => fieldState.didChange(value),
          onSubmitted: onSubmitted,
        );
      },
    );
  }
}

class _ZoneLegendChip extends StatelessWidget {
  final Color color;
  final String label;

  const _ZoneLegendChip({
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: colors.textMuted,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _PacingZoneControlRow extends StatelessWidget {
  final String label;
  final double sliderValue;
  final double min;
  final double max;
  final Color accentColor;
  final ValueChanged<double> onSliderChanged;
  final Widget field;
  final String? errorText;

  const _PacingZoneControlRow({
    required this.label,
    required this.sliderValue,
    required this.min,
    required this.max,
    required this.accentColor,
    required this.onSliderChanged,
    required this.field,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: accentColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            SizedBox(
              width: 68,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: accentColor,
                  inactiveTrackColor: colors.surfaceLevel1,
                  thumbColor: accentColor,
                  overlayColor: accentColor.withValues(alpha: 0.14),
                  trackHeight: 4,
                ),
                child: Slider(
                  value: sliderValue.clamp(min, max),
                  min: min,
                  max: max,
                  divisions: (max - min).round(),
                  onChanged: onSliderChanged,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 72,
              child: field,
            ),
          ],
        ),
        if (errorText != null) ...[
          const SizedBox(height: 4),
          _ValidationMessageRow(message: errorText!),
        ],
      ],
    );
  }
}

class _ValidationMessageRow extends StatelessWidget {
  final String message;

  const _ValidationMessageRow({required this.message});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Icon(
          Icons.error_outline_rounded,
          size: 14,
          color: colors.paceRush,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: colors.paceRush,
            ),
          ),
        ),
      ],
    );
  }
}

class _EditorLabeledField extends StatelessWidget {
  final String label;
  final Widget child;

  const _EditorLabeledField({
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: colors.textLabel,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}
