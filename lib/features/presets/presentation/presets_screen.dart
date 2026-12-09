import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/providers/plan_provider.dart';
import '../../../core/theme/hud_colors.dart';
import '../../../core/widgets/paywall_sheet.dart';
import '../../../core/widgets/pro_badge.dart';
import '../../../core/widgets/pulsing_hero_fab.dart';
import '../../settings/presentation/settings_screen.dart';
import '../domain/speech_preset.dart';
import 'providers/preset_providers.dart';
import 'widgets/preset_editor_sheet.dart';

class PresetsScreen extends StatelessWidget {
  static const Key createPresetButtonKey = Key('presets_create_button');
  static const Key settingsButtonKey = Key('presets_settings_button');
  static const Key viewAllPresetsButtonKey = Key('presets_view_all_button');

  const PresetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EnsureProviderScope(
      child: _PresetsScreenBody(),
    );
  }
}

class _PresetsScreenBody extends ConsumerWidget {
  const _PresetsScreenBody();

  Future<void> _openCreateSheet(
    BuildContext context, {
    required bool isAtFreeLimit,
  }) async {
    HapticFeedback.selectionClick();
    if (isAtFreeLimit) {
      final unlocked = await showPaywallSheet(
        context,
        feature: ProFeature.unlimitedPresets,
      );
      if (!unlocked || !context.mounted) return;
    }
    final created = await showPresetEditorSheet(context);
    if (created != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Created "${created.title}".'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openEditSheet(
    BuildContext context,
    SpeechPreset preset,
  ) async {
    HapticFeedback.selectionClick();
    final updated = await showPresetEditorSheet(
      context,
      initialPreset: preset,
    );
    if (updated != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Updated "${updated.title}".'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _duplicatePreset(
    BuildContext context,
    WidgetRef ref,
    SpeechPreset preset, {
    required bool isAtFreeLimit,
  }) async {
    HapticFeedback.selectionClick();
    if (isAtFreeLimit) {
      final unlocked = await showPaywallSheet(
        context,
        feature: ProFeature.unlimitedPresets,
      );
      if (!unlocked || !context.mounted) return;
    }
    final copy = await ref
        .read(activePresetProvider.notifier)
        .duplicatePreset(preset);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Duplicated as "${copy.title}".'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _confirmAndDeletePreset({
    required BuildContext context,
    required WidgetRef ref,
    required SpeechPreset preset,
    required int sessionCount,
  }) async {
    HapticFeedback.selectionClick();
    final colors = context.colors;

    final sessionWarning = sessionCount > 0
        ? 'This will permanently delete "${preset.title}" along with $sessionCount recorded rehearsal ${sessionCount == 1 ? 'session' : 'sessions'}.'
        : 'This will permanently delete "${preset.title}".';
    final activeNote = preset.isActive
        ? ' Another saved preset will automatically become active.'
        : '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: colors.surfaceLevel1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            'Delete Preset?',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: colors.textHeading,
            ),
          ),
          content: Text(
            '$sessionWarning$activeNote',
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: colors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                'Cancel',
                style: TextStyle(color: colors.textMuted),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.paceRushRed,
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;
    final deleted = await ref
        .read(activePresetProvider.notifier)
        .deletePreset(preset.id);
    if (deleted && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Deleted "${preset.title}".'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _openAllPresetsSheet(BuildContext context) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AllPresetsSheet(
        onActivate: (ref, preset) {
          if (preset.isActive) return;
          HapticFeedback.selectionClick();
          ref.read(activePresetProvider.notifier).setActivePreset(preset.id);
        },
        onEdit: (sheetContext, preset) => _openEditSheet(sheetContext, preset),
        onDuplicate: (sheetContext, ref, preset, isAtFreeLimit) =>
            _duplicatePreset(
          sheetContext,
          ref,
          preset,
          isAtFreeLimit: isAtFreeLimit,
        ),
        onDelete: (sheetContext, ref, preset, sessionCount) =>
            _confirmAndDeletePreset(
          context: sheetContext,
          ref: ref,
          preset: preset,
          sessionCount: sessionCount,
        ),
      ),
    );
  }

  List<SpeechPreset> _recentVisiblePresets(List<SpeechPreset> presets) {
    if (presets.length <= 5) return presets;
    final activeIdx = presets.indexWhere((p) => p.isActive);
    final top = presets.take(5).toList();
    if (activeIdx >= 5) {
      top[4] = presets[activeIdx];
    }
    return top;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final isPro = ref.watch(isProProvider);
    final presetsAsync = ref.watch(presetsListProvider);
    final activeAsync = ref.watch(activePresetProvider);
    final countsAsync = ref.watch(presetSessionCountsProvider);

    final presets = presetsAsync.value ?? const <SpeechPreset>[];
    final bool isAtFreeLimit =
        !isPro && presets.length >= PlanLimits.maxFreePresets;
    final SpeechPreset activePreset = activeAsync.value ??
        (presets.isNotEmpty
            ? presets.firstWhere(
                (p) => p.isActive,
                orElse: () => presets.first,
              )
            : SpeechPreset.defaultCapstone());
    final sessionCounts = countsAsync.value ?? const <String, int>{};
    final bool canDeletePresets = presets.length > 1;

    return Material(
      color: colors.surfaceLevel0,
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20.0, 16.0, 20.0, 108.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Presets',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.4,
                            color: colors.textHeading,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Manage your speech pacing presets and targets',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 42,
                    height: 42,
                    child: Material(
                      color: colors.surfaceLevel1,
                      shape: const CircleBorder(),
                      child: IconButton(
                        key: PresetsScreen.settingsButtonKey,
                        tooltip: 'Settings',
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          Icons.settings_rounded,
                          size: 20,
                          color: colors.textPrimary,
                        ),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const SettingsScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildHeroBanner(
                context: context,
                colors: colors,
                activePreset: activePreset,
                isAtFreeLimit: isAtFreeLimit,
              ),
              const SizedBox(height: 14),
              _buildCalibrationCard(
                context: context,
                colors: colors,
                activePreset: activePreset,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Saved Presets',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              letterSpacing: -0.3,
                              color: colors.textHeading,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.brandPrimary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            isPro
                                ? '${presets.length}'
                                : '${presets.length}/${PlanLimits.maxFreePresets}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: colors.brandPrimary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        if (isAtFreeLimit) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => showPaywallSheet(
                              context,
                              feature: ProFeature.unlimitedPresets,
                            ),
                            child: const ProBadge(
                              label: 'GO PRO',
                              showIcon: true,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (presets.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      key: PresetsScreen.viewAllPresetsButtonKey,
                      onPressed: () => _openAllPresetsSheet(context),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'View All',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.brandPrimary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              if (presetsAsync.isLoading && presets.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 36),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                _buildSavedPresetsList(
                  context: context,
                  ref: ref,
                  colors: colors,
                  presets: _recentVisiblePresets(presets),
                  sessionCounts: sessionCounts,
                  canDeletePresets: canDeletePresets,
                  isAtFreeLimit: isAtFreeLimit,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroBanner({
    required BuildContext context,
    required UpstageColors colors,
    required SpeechPreset activePreset,
    required bool isAtFreeLimit,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 44, bottom: 30),
          child: Container(
            width: double.infinity,
            height: 148,
            padding: const EdgeInsets.fromLTRB(148, 16, 18, 16),
            decoration: BoxDecoration(
              color: AppColors.brandPrimary,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'ACTIVE SPEECH PRESET',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  activePreset.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.3,
                    height: 1.2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${activePreset.wpmRangeLabel} • ${activePreset.shortDurationLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.94),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 4,
          top: 0,
          bottom: 30,
          child: IgnorePointer(
            child: Image.asset(
              AppAssets.profilesGraphics,
              width: 146,
              fit: BoxFit.contain,
              alignment: Alignment.bottomCenter,
              errorBuilder: (context, error, stackTrace) => SizedBox(
                width: 146,
                child: Center(
                  child: Icon(
                    Icons.tune_rounded,
                    size: 52,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 8,
          bottom: 0,
          child: PulsingHeroFab(
            buttonKey: PresetsScreen.createPresetButtonKey,
            icon: Icons.add_rounded,
            tooltip: 'New Preset',
            ringBorderColor: colors.surfaceLevel0,
            onPressed: () =>
                _openCreateSheet(context, isAtFreeLimit: isAtFreeLimit),
          ),
        ),
      ],
    );
  }

  Widget _buildCalibrationCard({
    required BuildContext context,
    required UpstageColors colors,
    required SpeechPreset activePreset,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(18),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _CalibrationColumn(
                topLabel: 'Target Cadence',
                value: activePreset.wpmRangeLabel,
                bottomLabel: 'Target Zone',
                onTap: () => _openEditSheet(context, activePreset),
              ),
            ),
            Container(
              width: 1,
              margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              color: colors.surfaceLevel2,
            ),
            Expanded(
              child: _CalibrationColumn(
                topLabel: 'Duration & Rush Limit',
                value: activePreset.shortDurationLabel,
                bottomLabel: 'Rush > ${activePreset.rushThreshold} WPM',
                onTap: () => _openEditSheet(context, activePreset),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSavedPresetsList({
    required BuildContext context,
    required WidgetRef ref,
    required UpstageColors colors,
    required List<SpeechPreset> presets,
    required Map<String, int> sessionCounts,
    required bool canDeletePresets,
    required bool isAtFreeLimit,
  }) {
    return _SavedPresetsCardList(
      presets: presets,
      sessionCounts: sessionCounts,
      canDeletePresets: canDeletePresets,
      isAtFreeLimit: isAtFreeLimit,
      onActivate: (preset) {
        if (preset.isActive) return;
        HapticFeedback.selectionClick();
        ref.read(activePresetProvider.notifier).setActivePreset(preset.id);
      },
      onEdit: (preset) => _openEditSheet(context, preset),
      onDuplicate: (preset) => _duplicatePreset(
        context,
        ref,
        preset,
        isAtFreeLimit: isAtFreeLimit,
      ),
      onDelete: (preset, count) => _confirmAndDeletePreset(
        context: context,
        ref: ref,
        preset: preset,
        sessionCount: count,
      ),
    );
  }
}

class _CalibrationColumn extends StatelessWidget {
  final String topLabel;
  final String value;
  final String bottomLabel;
  final VoidCallback? onTap;

  const _CalibrationColumn({
    required this.topLabel,
    required this.value,
    required this.bottomLabel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        topLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 15,
                      color: colors.textMuted,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.4,
                    color: colors.textHeading,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  bottomLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: colors.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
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

class _SavedPresetsCardList extends StatelessWidget {
  final List<SpeechPreset> presets;
  final Map<String, int> sessionCounts;
  final bool canDeletePresets;
  final bool isAtFreeLimit;
  final String rowKeyPrefix;
  final ValueChanged<SpeechPreset> onActivate;
  final ValueChanged<SpeechPreset> onEdit;
  final ValueChanged<SpeechPreset> onDuplicate;
  final void Function(SpeechPreset preset, int sessionCount) onDelete;

  const _SavedPresetsCardList({
    required this.presets,
    required this.sessionCounts,
    required this.canDeletePresets,
    required this.isAtFreeLimit,
    this.rowKeyPrefix = '',
    required this.onActivate,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: colors.surfaceLevel1,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < presets.length; i++) ...[
            _SavedPresetRow(
              preset: presets[i],
              canDelete: canDeletePresets,
              keyPrefix: rowKeyPrefix,
              onActivate: () => onActivate(presets[i]),
              onEdit: () => onEdit(presets[i]),
              onDuplicate: () => onDuplicate(presets[i]),
              onDelete: () =>
                  onDelete(presets[i], sessionCounts[presets[i].id] ?? 0),
            ),
            if (i < presets.length - 1)
              Container(
                height: 1,
                color: colors.surfaceLevel0,
              ),
          ],
        ],
      ),
    );
  }
}

class _SavedPresetRow extends StatelessWidget {
  final SpeechPreset preset;
  final bool canDelete;
  final String keyPrefix;
  final VoidCallback onActivate;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  const _SavedPresetRow({
    required this.preset,
    required this.canDelete,
    this.keyPrefix = '',
    required this.onActivate,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      key: ValueKey('${keyPrefix}preset_card_${preset.id}'),
      color: Colors.transparent,
      child: InkWell(
        onTap: onActivate,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 6, 13),
          child: Row(
            children: [
              Container(
                key: preset.isActive
                    ? ValueKey('${keyPrefix}preset_active_indicator_${preset.id}')
                    : null,
                width: 3,
                height: 34,
                decoration: BoxDecoration(
                  color: preset.isActive
                      ? colors.brandPrimary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.textHeading,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${preset.wpmRangeLabel} • ${preset.compactDurationLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: colors.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                key: ValueKey('${keyPrefix}preset_menu_${preset.id}'),
                tooltip: 'Preset actions',
                color: colors.surfaceLevel1,
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 19,
                  color: colors.textMuted,
                ),
                onSelected: (action) {
                  switch (action) {
                    case 'activate':
                      onActivate();
                    case 'edit':
                      onEdit();
                    case 'duplicate':
                      onDuplicate();
                    case 'delete':
                      onDelete();
                  }
                },
                itemBuilder: (_) => [
                  if (!preset.isActive)
                    const PopupMenuItem<String>(
                      value: 'activate',
                      child: Text('Set as Active'),
                    ),
                  const PopupMenuItem<String>(
                    value: 'edit',
                    child: Text('Edit'),
                  ),
                  const PopupMenuItem<String>(
                    value: 'duplicate',
                    child: Text('Duplicate'),
                  ),
                  if (canDelete)
                    const PopupMenuItem<String>(
                      value: 'delete',
                      child: Text(
                        'Delete',
                        style: TextStyle(color: AppColors.paceRushRed),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllPresetsSheet extends ConsumerWidget {
  final void Function(WidgetRef ref, SpeechPreset preset) onActivate;
  final Future<void> Function(BuildContext context, SpeechPreset preset) onEdit;
  final Future<void> Function(
    BuildContext context,
    WidgetRef ref,
    SpeechPreset preset,
    bool isAtFreeLimit,
  ) onDuplicate;
  final Future<void> Function(
    BuildContext context,
    WidgetRef ref,
    SpeechPreset preset,
    int sessionCount,
  ) onDelete;

  const _AllPresetsSheet({
    required this.onActivate,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final isPro = ref.watch(isProProvider);
    final presets =
        ref.watch(presetsListProvider).value ?? const <SpeechPreset>[];
    final sessionCounts =
        ref.watch(presetSessionCountsProvider).value ?? const <String, int>{};
    final bool canDeletePresets = presets.length > 1;
    final bool isAtFreeLimit =
        !isPro && presets.length >= PlanLimits.maxFreePresets;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceLevel0,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: colors.surfaceLevel2)),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.82,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.surfaceLevel2,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'All Presets',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: -0.3,
                                  color: colors.textHeading,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${presets.length} ${presets.length == 1 ? 'preset' : 'presets'} saved',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: colors.textMuted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isAtFreeLimit) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => showPaywallSheet(
                              context,
                              feature: ProFeature.unlimitedPresets,
                            ),
                            child: const ProBadge(
                              label: 'GO PRO',
                              showIcon: true,
                            ),
                          ),
                        ],
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 40,
                          height: 40,
                          child: Material(
                            color: colors.surfaceLevel1,
                            shape: const CircleBorder(),
                            child: IconButton(
                              tooltip: 'Close',
                              padding: EdgeInsets.zero,
                              icon: Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: colors.textPrimary,
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: _SavedPresetsCardList(
                    presets: presets,
                    sessionCounts: sessionCounts,
                    canDeletePresets: canDeletePresets,
                    isAtFreeLimit: isAtFreeLimit,
                    rowKeyPrefix: 'all_presets_',
                    onActivate: (preset) => onActivate(ref, preset),
                    onEdit: (preset) => onEdit(context, preset),
                    onDuplicate: (preset) => onDuplicate(
                      context,
                      ref,
                      preset,
                      isAtFreeLimit,
                    ),
                    onDelete: (preset, count) =>
                        onDelete(context, ref, preset, count),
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
