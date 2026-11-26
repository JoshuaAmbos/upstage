import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/models/target_profile.dart';
import '../../../../core/theme/hud_colors.dart';
import '../../../../core/widgets/pacing_spectrum_bar.dart';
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

class ProfileEditorSheet extends ConsumerStatefulWidget {
  static const Key titleFieldKey = Key('profile_editor_title_field');
  static const Key minWpmFieldKey = Key('profile_editor_min_wpm_field');
  static const Key maxWpmFieldKey = Key('profile_editor_max_wpm_field');
  static const Key rushFieldKey = Key('profile_editor_rush_field');
  static const Key durationFieldKey = Key('profile_editor_duration_field');
  static const Key setActiveSwitchKey = Key('profile_editor_set_active_switch');
  static const Key submitButtonKey = Key('profile_editor_submit_button');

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
  static const double _sliderMinWpm = 90;
  static const double _sliderMaxWpm = 200;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _minWpmController;
  late final TextEditingController _maxWpmController;
  late final TextEditingController _rushController;
  late final TextEditingController _durationController;

  late bool _setAsActive;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialProfile;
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
      text: (initial?.durationMinutes ?? 10).toString(),
    );
    _setAsActive = initial?.isActive ?? true;

    _minWpmController.addListener(_onSpectrumTextChanged);
    _maxWpmController.addListener(_onSpectrumTextChanged);
    _rushController.addListener(_onSpectrumTextChanged);
  }

  @override
  void dispose() {
    _minWpmController.removeListener(_onSpectrumTextChanged);
    _maxWpmController.removeListener(_onSpectrumTextChanged);
    _rushController.removeListener(_onSpectrumTextChanged);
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
      (int.tryParse(_minWpmController.text.trim()) ?? 130).clamp(75, 195);

  int get _previewMaxWpm {
    final parsed = int.tryParse(_maxWpmController.text.trim()) ?? 155;
    return parsed > _previewMinWpm ? parsed : _previewMinWpm + 10;
  }

  int get _previewRushWpm {
    final parsed = int.tryParse(_rushController.text.trim()) ?? 170;
    return parsed > _previewMaxWpm ? parsed : _previewMaxWpm + 15;
  }

  void _applyPresetTemplate(TargetProfile preset) {
    HapticFeedback.selectionClick();
    final currentTitle = _titleController.text.trim();
    final matchesPresetOrEmpty = currentTitle.isEmpty ||
        TargetProfile.presets.any(
          (p) => p.title.toLowerCase() == currentTitle.toLowerCase(),
        );
    if (matchesPresetOrEmpty) {
      _titleController.text = preset.title;
    }
    _minWpmController.text = preset.minWpm.toString();
    _maxWpmController.text = preset.maxWpm.toString();
    _rushController.text = preset.rushThreshold.toString();
    _durationController.text = preset.durationMinutes.toString();
    setState(() {});
  }

  void _onRangeSliderChanged(RangeValues values) {
    final int nextMin = values.start.round();
    final int nextMax = values.end.round();
    if (nextMin == _previewMinWpm && nextMax == _previewMaxWpm) return;
    HapticFeedback.selectionClick();
    _minWpmController.text = nextMin.toString();
    _maxWpmController.text = nextMax.toString();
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

  Future<void> _handleSave(List<SpeechProfile> existingProfiles) async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    FocusScope.of(context).unfocus();

    final title = _titleController.text.trim();
    final minWpm = int.parse(_minWpmController.text.trim());
    final maxWpm = int.parse(_maxWpmController.text.trim());
    final rushThreshold = int.parse(_rushController.text.trim());
    final durationMinutes = int.parse(_durationController.text.trim());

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
    final profilesAsync = ref.watch(profilesListProvider);
    final existingProfiles = profilesAsync.value ?? const <SpeechProfile>[];
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    final double sliderStart =
        _previewMinWpm.toDouble().clamp(_sliderMinWpm, _sliderMaxWpm - 5);
    final double sliderEnd =
        _previewMaxWpm.toDouble().clamp(sliderStart + 5, _sliderMaxWpm);

    final bool lockedActive = widget.initialProfile?.isActive ?? false;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceLevel1,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: colors.inputBorder),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.inputBorder,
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
                                  ? 'Adjust target WPM zone, rush limit, or rehearsal duration.'
                                  : 'Choose a template or set custom pacing targets.',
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
                      'TEMPLATES',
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
                      children: TargetProfile.presets.map((preset) {
                        return ActionChip(
                          backgroundColor: colors.surfaceLevel2,
                          side: BorderSide(color: colors.inputBorder),
                          label: Text(
                            preset.title,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                          onPressed: () => _applyPresetTemplate(preset),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.surfaceLevel2,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.inputBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'LIVE SPECTRUM',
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
                                '$_previewMinWpm–$_previewMaxWpm WPM • Rush >$_previewRushWpm',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: colors.paceTarget,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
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
                        ),
                        const SizedBox(height: 4),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: colors.paceTarget,
                            inactiveTrackColor: colors.inputBorder,
                            thumbColor: colors.brandPrimary,
                            overlayColor:
                                colors.brandPrimary.withValues(alpha: 0.14),
                            trackHeight: 4,
                          ),
                          child: RangeSlider(
                            values: RangeValues(sliderStart, sliderEnd),
                            min: _sliderMinWpm,
                            max: _sliderMaxWpm,
                            divisions: (_sliderMaxWpm - _sliderMinWpm).toInt(),
                            onChanged: _onRangeSliderChanged,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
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
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _EditorLabeledField(
                          label: 'Min WPM',
                          child: _buildNumberField(
                            fieldKey: ProfileEditorSheet.minWpmFieldKey,
                            controller: _minWpmController,
                            colors: colors,
                            hint: '130',
                            validator: (value) => _validatePositiveInt(
                              value,
                              maxAllowed: 300,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _EditorLabeledField(
                          label: 'Max WPM',
                          child: _buildNumberField(
                            fieldKey: ProfileEditorSheet.maxWpmFieldKey,
                            controller: _maxWpmController,
                            colors: colors,
                            hint: '155',
                            validator: (value) {
                              final base = _validatePositiveInt(
                                value,
                                maxAllowed: 350,
                              );
                              if (base != null) return base;
                              final max = int.parse(value!.trim());
                              final min =
                                  int.tryParse(_minWpmController.text.trim());
                              if (min != null && max <= min) {
                                return 'Must be > Min';
                              }
                              return null;
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _EditorLabeledField(
                          label: 'Rush Limit',
                          child: _buildNumberField(
                            fieldKey: ProfileEditorSheet.rushFieldKey,
                            controller: _rushController,
                            colors: colors,
                            hint: '170',
                            validator: (value) {
                              final base = _validatePositiveInt(
                                value,
                                maxAllowed: 400,
                              );
                              if (base != null) return base;
                              final rush = int.parse(value!.trim());
                              final max =
                                  int.tryParse(_maxWpmController.text.trim());
                              if (max != null && rush <= max) {
                                return 'Must be > Max';
                              }
                              return null;
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _EditorLabeledField(
                          label: 'Duration (mins)',
                          child: _buildNumberField(
                            fieldKey: ProfileEditorSheet.durationFieldKey,
                            controller: _durationController,
                            colors: colors,
                            hint: '10',
                            action: TextInputAction.done,
                            onSubmitted: (_) => _handleSave(existingProfiles),
                            validator: (value) => _validatePositiveInt(
                              value,
                              maxAllowed: 240,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (!lockedActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceLevel2,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.inputBorder),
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
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 50,
                          child: OutlinedButton(
                            onPressed: _isSaving
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: const Text('Cancel'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            key: ProfileEditorSheet.submitButtonKey,
                            onPressed: _isSaving
                                ? null
                                : () => _handleSave(existingProfiles),
                            child: Text(
                              widget.isEditing
                                  ? 'Save Changes'
                                  : 'Create Profile',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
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
  }) {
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
        fillColor: colors.surfaceLevel2,
        hintText: hint,
      ),
      validator: validator,
      onFieldSubmitted: onSubmitted,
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
            fontSize: 13,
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
