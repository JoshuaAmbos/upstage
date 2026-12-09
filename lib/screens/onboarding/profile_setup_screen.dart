import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/target_profile.dart';
import '../../core/theme/hud_colors.dart';
import '../../core/widgets/pacing_spectrum_bar.dart';
import 'onboarding_ready_screen.dart';
import 'widgets/onboarding_back_button.dart';
import 'widgets/onboarding_route.dart';
import 'widgets/onboarding_step_footer.dart';

class ProfileSetupStep extends StatefulWidget {
  static const int customOptionIndex = 3;

  final String speakerName;
  final int selectedIndex;
  final ValueChanged<int> onSelectOption;
  final GlobalKey<FormState> formKey;
  final TextEditingController titleController;
  final TextEditingController minWpmController;
  final TextEditingController maxWpmController;
  final TextEditingController rushController;
  final TextEditingController durationController;
  final VoidCallback onSubmitCustom;

  const ProfileSetupStep({
    super.key,
    required this.speakerName,
    required this.selectedIndex,
    required this.onSelectOption,
    required this.formKey,
    required this.titleController,
    required this.minWpmController,
    required this.maxWpmController,
    required this.rushController,
    required this.durationController,
    required this.onSubmitCustom,
  });

  @override
  State<ProfileSetupStep> createState() => _ProfileSetupStepState();
}

class _ProfileSetupStepState extends State<ProfileSetupStep> {
  static const double _sliderMinWpm = 90;
  static const double _sliderMaxWpm = 200;

  final GlobalKey _customSectionKey = GlobalKey();

  bool get _isCustomSelected =>
      widget.selectedIndex == ProfileSetupStep.customOptionIndex;

  @override
  void initState() {
    super.initState();
    widget.minWpmController.addListener(_onWpmTextChanged);
    widget.maxWpmController.addListener(_onWpmTextChanged);
    widget.rushController.addListener(_onWpmTextChanged);
  }

  @override
  void didUpdateWidget(covariant ProfileSetupStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.minWpmController != widget.minWpmController) {
      oldWidget.minWpmController.removeListener(_onWpmTextChanged);
      widget.minWpmController.addListener(_onWpmTextChanged);
    }
    if (oldWidget.maxWpmController != widget.maxWpmController) {
      oldWidget.maxWpmController.removeListener(_onWpmTextChanged);
      widget.maxWpmController.addListener(_onWpmTextChanged);
    }
    if (oldWidget.rushController != widget.rushController) {
      oldWidget.rushController.removeListener(_onWpmTextChanged);
      widget.rushController.addListener(_onWpmTextChanged);
    }
  }

  @override
  void dispose() {
    widget.minWpmController.removeListener(_onWpmTextChanged);
    widget.maxWpmController.removeListener(_onWpmTextChanged);
    widget.rushController.removeListener(_onWpmTextChanged);
    super.dispose();
  }

  void _onWpmTextChanged() {
    if (_isCustomSelected) setState(() {});
  }

  int get _previewMinWpm =>
      (int.tryParse(widget.minWpmController.text.trim()) ?? 130)
          .clamp(75, 195);

  int get _previewMaxWpm {
    final parsed = int.tryParse(widget.maxWpmController.text.trim()) ?? 155;
    return parsed > _previewMinWpm ? parsed : _previewMinWpm + 10;
  }

  int get _previewRushWpm {
    final parsed = int.tryParse(widget.rushController.text.trim()) ?? 170;
    return parsed > _previewMaxWpm ? parsed : _previewMaxWpm + 15;
  }

  void _handleOptionTap(int index) {
    HapticFeedback.selectionClick();
    if (widget.selectedIndex == index) return;
    widget.onSelectOption(index);

    if (index == ProfileSetupStep.customOptionIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _customSectionKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOut,
            alignment: 0.15,
          );
        }
      });
    } else {
      FocusScope.of(context).unfocus();
    }
  }

  void _onRangeSliderChanged(RangeValues values) {
    final int nextMin = values.start.round();
    final int nextMax = values.end.round();
    if (nextMin == _previewMinWpm && nextMax == _previewMaxWpm) return;
    HapticFeedback.selectionClick();
    widget.minWpmController.text = nextMin.toString();
    widget.maxWpmController.text = nextMax.toString();
  }

  String? _validatePositiveInt(String? value, {String message = 'Enter > 0'}) {
    final parsed = int.tryParse(value?.trim() ?? '');
    if (parsed == null || parsed <= 0) return message;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.symmetric(
            horizontal: 32.0,
            vertical: 20.0,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight:
                  (constraints.maxHeight - 40.0).clamp(0.0, double.infinity),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Let's set up your first target,\n${widget.speakerName}!",
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.5,
                    height: 1.2,
                    color: colors.textHeading,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose a preset or customize your pace target.',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    height: 1.4,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                ...List.generate(
                  TargetProfile.presets.length,
                  (index) {
                    final preset = TargetProfile.presets[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ProfileOptionCard(
                        title: preset.title,
                        subtitle: preset.presetSubtitle,
                        isSelected: widget.selectedIndex == index,
                        spectrumBar: PacingSpectrumBar(
                          minWpm: preset.minWpm,
                          maxWpm: preset.maxWpm,
                          rushThreshold: preset.rushThreshold,
                        ),
                        onTap: () => _handleOptionTap(index),
                      ),
                    );
                  },
                ),
                _ProfileOptionCard(
                  title: 'Custom',
                  subtitle: 'Set your own WPM & duration',
                  isSelected: _isCustomSelected,
                  onTap: () =>
                      _handleOptionTap(ProfileSetupStep.customOptionIndex),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: _isCustomSelected
                      ? Padding(
                          key: _customSectionKey,
                          padding: const EdgeInsets.only(top: 16),
                          child: _buildCustomForm(colors),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCustomForm(UpstageColors colors) {
    final double sliderStart =
        _previewMinWpm.toDouble().clamp(_sliderMinWpm, _sliderMaxWpm - 5);
    final double sliderEnd =
        _previewMaxWpm.toDouble().clamp(sliderStart + 5, _sliderMaxWpm);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.inputBorder),
      ),
      child: Form(
        key: widget.formKey,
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
                Text(
                  '$_previewMinWpm–$_previewMaxWpm WPM',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.paceTarget,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            PacingSpectrumBar(
              minWpm: _previewMinWpm,
              maxWpm: _previewMaxWpm,
              rushThreshold: _previewRushWpm,
            ),
            const SizedBox(height: 6),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: colors.paceTarget,
                inactiveTrackColor: colors.inputBorder,
                thumbColor: colors.brandPrimary,
                overlayColor: colors.brandPrimary.withValues(alpha: 0.14),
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
            const SizedBox(height: 6),
            _LabeledField(
              label: 'Profile Title',
              child: TextFormField(
                controller: widget.titleController,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                style: TextStyle(fontSize: 15, color: colors.textPrimary),
                cursorColor: colors.brandPrimary,
                decoration: const InputDecoration(
                  hintText: 'e.g. Keynote Practice',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter a profile title.';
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
                  child: _LabeledField(
                    label: 'Min WPM',
                    child: _buildNumberField(
                      controller: widget.minWpmController,
                      colors: colors,
                      hint: '130',
                      validator: (value) => _validatePositiveInt(value),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _LabeledField(
                    label: 'Max WPM',
                    child: _buildNumberField(
                      controller: widget.maxWpmController,
                      colors: colors,
                      hint: '155',
                      validator: (value) {
                        final max = int.tryParse(value?.trim() ?? '');
                        if (max == null || max <= 0) return 'Enter > 0';
                        final min =
                            int.tryParse(widget.minWpmController.text.trim());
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
                  child: _LabeledField(
                    label: 'Rush Limit',
                    child: _buildNumberField(
                      controller: widget.rushController,
                      colors: colors,
                      hint: '170',
                      validator: (value) {
                        final rush = int.tryParse(value?.trim() ?? '');
                        if (rush == null || rush <= 0) return 'Enter > 0';
                        final max =
                            int.tryParse(widget.maxWpmController.text.trim());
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
                  child: _LabeledField(
                    label: 'Duration (mins)',
                    child: _buildNumberField(
                      controller: widget.durationController,
                      colors: colors,
                      hint: '10',
                      action: TextInputAction.done,
                      onSubmitted: (_) => widget.onSubmitCustom(),
                      validator: (value) => _validatePositiveInt(value),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNumberField({
    required TextEditingController controller,
    required UpstageColors colors,
    required String hint,
    required FormFieldValidator<String> validator,
    TextInputAction action = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextFormField(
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
        hintText: hint,
        errorMaxLines: 2,
      ),
      validator: validator,
      onFieldSubmitted: onSubmitted,
    );
  }
}

class ProfileSetupScreen extends StatefulWidget {
  final String speakerName;
  final ValueChanged<TargetProfile>? onContinue;

  const ProfileSetupScreen({
    super.key,
    required this.speakerName,
    this.onContinue,
  });

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _minWpmController = TextEditingController();
  final TextEditingController _maxWpmController = TextEditingController();
  final TextEditingController _rushController = TextEditingController();
  final TextEditingController _durationController = TextEditingController();

  int _selectedIndex = 0;

  @override
  void dispose() {
    _titleController.dispose();
    _minWpmController.dispose();
    _maxWpmController.dispose();
    _rushController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  void _handleContinue() {
    late final TargetProfile profile;
    if (_selectedIndex == ProfileSetupStep.customOptionIndex) {
      if (!(_formKey.currentState?.validate() ?? false)) return;
      profile = TargetProfile(
        title: _titleController.text.trim(),
        minWpm: int.parse(_minWpmController.text.trim()),
        maxWpm: int.parse(_maxWpmController.text.trim()),
        rushThreshold: int.parse(_rushController.text.trim()),
        durationMinutes: int.parse(_durationController.text.trim()),
      );
    } else {
      profile = TargetProfile.presets[_selectedIndex];
    }

    FocusScope.of(context).unfocus();
    if (widget.onContinue != null) {
      widget.onContinue!(profile);
      return;
    }

    Navigator.of(context).push(
      buildOnboardingRoute(
        OnboardingReadyScreen(
          speakerName: widget.speakerName,
          profile: profile,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.surfaceLevel0,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const OnboardingBackButton(),
            Expanded(
              child: ProfileSetupStep(
                speakerName: widget.speakerName,
                selectedIndex: _selectedIndex,
                onSelectOption: (index) =>
                    setState(() => _selectedIndex = index),
                formKey: _formKey,
                titleController: _titleController,
                minWpmController: _minWpmController,
                maxWpmController: _maxWpmController,
                rushController: _rushController,
                durationController: _durationController,
                onSubmitCustom: _handleContinue,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(32.0, 12.0, 32.0, 0.0),
              child: OnboardingStepFooter(
                buttonLabel: 'Continue',
                onPressed: _handleContinue,
                currentStep: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileOptionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isSelected;
  final Widget? spectrumBar;
  final VoidCallback onTap;

  const _ProfileOptionCard({
    required this.title,
    required this.subtitle,
    required this.isSelected,
    this.spectrumBar,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: colors.surfaceLevel1,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? colors.brandPrimary : colors.inputBorder,
              width: isSelected ? 1.5 : 1,
            ),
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
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            color: colors.textMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color:
                          isSelected ? colors.brandPrimary : Colors.transparent,
                      border: Border.all(
                        color: isSelected
                            ? colors.brandPrimary
                            : colors.inputBorder,
                        width: 1.5,
                      ),
                    ),
                    child: isSelected
                        ? const Icon(
                            Icons.check_rounded,
                            size: 13,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ],
              ),
              if (spectrumBar != null) ...[
                const SizedBox(height: 8),
                spectrumBar!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final Widget child;

  const _LabeledField({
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
