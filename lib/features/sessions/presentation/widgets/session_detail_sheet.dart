import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers/app_preferences_provider.dart';
import '../../../../core/theme/hud_colors.dart';
import '../../../../core/widgets/speaker_avatar.dart';
import '../../../presets/domain/speech_preset.dart';
import '../../domain/rehearsal_session.dart';
import '../../domain/session_coaching_analyzer.dart';
import '../../domain/telemetry_point.dart';
import '../providers/session_providers.dart';
import 'coaching_takeaways_card.dart';
import 'pacing_timeline_card.dart';

Future<void> showSessionDetailSheet({
  required BuildContext context,
  required RehearsalSession session,
  required SpeechPreset preset,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => SessionDetailSheet(
      session: session,
      preset: preset,
    ),
  );
}

enum _SessionDetailTab { analysis, notesAndTranscript }

class SessionDetailSheet extends ConsumerStatefulWidget {
  static const Key analysisTabKey = Key('session_detail_analysis_tab');
  static const Key notesTranscriptTabKey =
      Key('session_detail_notes_transcript_tab');
  static const Key reflectionNotesFieldKey =
      Key('session_detail_reflection_notes_field');
  static const Key reflectionEditChipKey =
      Key('session_detail_reflection_edit_chip');
  static const Key copyTranscriptButtonKey =
      Key('session_detail_copy_transcript_button');
  static const Key transcriptToggleKey =
      Key('session_detail_transcript_toggle');
  static const Key transcriptSpeakerBadgeKey =
      Key('session_detail_transcript_speaker_badge');

  final RehearsalSession session;
  final SpeechPreset preset;

  const SessionDetailSheet({
    super.key,
    required this.session,
    required this.preset,
  });

  @override
  ConsumerState<SessionDetailSheet> createState() => _SessionDetailSheetState();
}

class _SessionDetailSheetState extends ConsumerState<SessionDetailSheet> {
  late final TextEditingController _notesController;
  final FocusNode _notesFocusNode = FocusNode();
  _SessionDetailTab _selectedTab = _SessionDetailTab.analysis;
  bool _isSaving = false;
  bool _isNotesFocused = false;
  bool _isTranscriptVisible = false;
  bool _copiedTranscript = false;
  Timer? _copiedResetTimer;
  late String _savedNotes;

  @override
  void initState() {
    super.initState();
    _savedNotes = widget.session.reflectionNotes ?? '';
    _notesController = TextEditingController(text: _savedNotes);
    _notesFocusNode.addListener(_onNotesFocusChanged);
  }

  void _onNotesFocusChanged() {
    if (!mounted) return;
    setState(() => _isNotesFocused = _notesFocusNode.hasFocus);
  }

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    _notesFocusNode.removeListener(_onNotesFocusChanged);
    _notesFocusNode.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _selectTab(_SessionDetailTab tab) {
    if (_selectedTab == tab) return;
    HapticFeedback.selectionClick();
    if (tab == _SessionDetailTab.analysis) {
      _notesFocusNode.unfocus();
    }
    setState(() => _selectedTab = tab);
  }

  Future<void> _copyTranscript(String transcript) async {
    await Clipboard.setData(ClipboardData(text: transcript));
    HapticFeedback.selectionClick();
    _copiedResetTimer?.cancel();
    if (!mounted) return;
    setState(() => _copiedTranscript = true);
    _copiedResetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _copiedTranscript = false);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Transcript copied to clipboard.'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _saveNotes() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    final trimmed = _notesController.text.trim();
    try {
      await ref.read(sessionRepositoryProvider).updateReflectionNotes(
            sessionId: widget.session.id,
            reflectionNotes: trimmed.isEmpty ? null : trimmed,
          );
      if (!mounted) return;
      setState(() {
        _savedNotes = trimmed;
        _isSaving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reflection notes saved.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
    }
  }

  void _toggleTranscript() {
    HapticFeedback.selectionClick();
    setState(() => _isTranscriptVisible = !_isTranscriptVisible);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final userAvatar = ref.watch(userAvatarProvider);
    final rawName = ref.watch(speakerNameProvider).value?.trim() ?? '';
    final speakerName = rawName.isNotEmpty ? rawName : 'Speaker';
    final speakerInitial =
        speakerName.isNotEmpty ? speakerName.characters.first.toUpperCase() : 'U';
    final telemetryAsync = ref.watch(sessionTelemetryProvider(widget.session.id));
    final transcript = widget.session.transcript?.trim() ?? '';
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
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
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.inputBorder,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.preset.title,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: colors.textHeading,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.session.startLabel,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: colors.textMuted),
                        onPressed: () => Navigator.of(context).pop(),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _SessionDetailTabBar(
                    selectedTab: _selectedTab,
                    onSelect: _selectTab,
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(24, 2, 24, 24 + bottomInset),
                child: _selectedTab == _SessionDetailTab.analysis
                    ? _buildAnalysisTab(context, telemetryAsync)
                    : _buildNotesAndTranscriptTab(
                        context: context,
                        transcript: transcript,
                        speakerName: speakerName,
                        speakerInitial: speakerInitial,
                        userAvatar: userAvatar,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnalysisTab(
    BuildContext context,
    AsyncValue<List<TelemetryPoint>> telemetryAsync,
  ) {
    final colors = context.colors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MetricGrid(session: widget.session),
        const SizedBox(height: 22),
        const _SectionLabel('PACING TIMELINE'),
        const SizedBox(height: 10),
        telemetryAsync.when(
          loading: () => Container(
            height: 148,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surfaceLevel2,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.inputBorder),
            ),
            child: const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (_, _) => Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceLevel2,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.inputBorder),
            ),
            child: Text(
              'Unable to load pacing timeline.',
              style: TextStyle(fontSize: 13, color: colors.textMuted),
            ),
          ),
          data: (points) => PacingTimelineCard(
            points: points,
            preset: widget.preset,
            durationSeconds: widget.session.actualDurationSeconds,
          ),
        ),
        const SizedBox(height: 22),
        const _SectionLabel('COACHING TAKEAWAYS'),
        const SizedBox(height: 10),
        CoachingTakeawaysCard(
          report: SessionCoachingAnalyzer.analyze(
            session: widget.session,
            preset: widget.preset,
            points: telemetryAsync.value ?? const [],
          ),
        ),
      ],
    );
  }

  Widget _buildNotesAndTranscriptTab({
    required BuildContext context,
    required String transcript,
    required String speakerName,
    required String speakerInitial,
    required dynamic userAvatar,
  }) {
    final colors = context.colors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: _SectionLabel('REFLECTION NOTES'),
            ),
            const SizedBox(width: 8),
            Material(
              color: _isNotesFocused
                  ? colors.brandPrimary.withValues(alpha: 0.14)
                  : colors.surfaceLevel2,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                key: SessionDetailSheet.reflectionEditChipKey,
                borderRadius: BorderRadius.circular(999),
                onTap: () {
                  HapticFeedback.selectionClick();
                  _notesFocusNode.requestFocus();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _isNotesFocused
                          ? colors.brandPrimary.withValues(alpha: 0.5)
                          : colors.inputBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.edit_rounded,
                        size: 12.5,
                        color: _isNotesFocused
                            ? colors.brandPrimary
                            : colors.textSecondary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _isNotesFocused
                            ? 'Editing'
                            : (_notesController.text.trim().isEmpty
                                ? 'Tap to add'
                                : 'Tap to edit'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _isNotesFocused
                              ? colors.brandPrimary
                              : colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextFormField(
          key: SessionDetailSheet.reflectionNotesFieldKey,
          controller: _notesController,
          focusNode: _notesFocusNode,
          maxLines: 5,
          minLines: 4,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(fontSize: 14, color: colors.textPrimary),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Tap here to add notes about this rehearsal...',
            hintStyle: TextStyle(
              color: colors.textMuted.withValues(alpha: 0.75),
            ),
            filled: true,
            fillColor: colors.surfaceLevel0,
            contentPadding: const EdgeInsets.all(14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: colors.inputBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: colors.brandPrimary.withValues(alpha: 0.35),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: colors.brandPrimary,
                width: 1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: ElevatedButton(
            onPressed: _isSaving ||
                    _notesController.text.trim() == _savedNotes.trim()
                ? null
                : _saveNotes,
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.brandPrimary,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 11,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Save Notes',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
          ),
        ),
        if (transcript.isNotEmpty) ...[
          const SizedBox(height: 24),
          Row(
            children: [
              const _SectionLabel('TRANSCRIPT'),
              const SizedBox(width: 10),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    key: SessionDetailSheet.transcriptSpeakerBadgeKey,
                    padding: const EdgeInsets.fromLTRB(4, 3, 9, 3),
                    decoration: BoxDecoration(
                      color: colors.surfaceLevel2,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: colors.inputBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SpeakerAvatar(
                          avatar: userAvatar,
                          fallbackInitial: speakerInitial,
                          radius: 9,
                          backgroundColor:
                              colors.brandPrimary.withValues(alpha: 0.16),
                          foregroundColor: colors.brandPrimary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            speakerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!_isTranscriptVisible)
            Material(
              color: colors.surfaceLevel2,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: SessionDetailSheet.transcriptToggleKey,
                borderRadius: BorderRadius.circular(14),
                onTap: _toggleTranscript,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.inputBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 18,
                        color: colors.brandPrimary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Transcript hidden • Tap to show',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.expand_more_rounded,
                        size: 18,
                        color: colors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: colors.surfaceLevel2,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.inputBorder),
              ),
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 84, 14),
                    child: SelectableText(
                      transcript,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: _copiedTranscript
                              ? 'Copied'
                              : 'Copy transcript',
                          child: Material(
                            color:
                                colors.surfaceLevel1.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              key: SessionDetailSheet.copyTranscriptButtonKey,
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => _copyTranscript(transcript),
                              child: Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: _copiedTranscript
                                        ? colors.paceTarget
                                            .withValues(alpha: 0.55)
                                        : colors.inputBorder,
                                  ),
                                ),
                                child: Icon(
                                  _copiedTranscript
                                      ? Icons.check_rounded
                                      : Icons.copy_rounded,
                                  size: 16,
                                  color: _copiedTranscript
                                      ? colors.paceTarget
                                      : colors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Tooltip(
                          message: 'Hide transcript',
                          child: Material(
                            color:
                                colors.surfaceLevel1.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              key: SessionDetailSheet.transcriptToggleKey,
                              borderRadius: BorderRadius.circular(10),
                              onTap: _toggleTranscript,
                              child: Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: colors.inputBorder,
                                  ),
                                ),
                                child: Icon(
                                  Icons.visibility_off_outlined,
                                  size: 16,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _SessionDetailTabBar extends StatelessWidget {
  final _SessionDetailTab selectedTab;
  final ValueChanged<_SessionDetailTab> onSelect;

  const _SessionDetailTabBar({
    required this.selectedTab,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceLevel2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.inputBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SessionDetailTabButton(
              key: SessionDetailSheet.analysisTabKey,
              label: 'Analysis',
              icon: Icons.insights_rounded,
              selected: selectedTab == _SessionDetailTab.analysis,
              onTap: () => onSelect(_SessionDetailTab.analysis),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _SessionDetailTabButton(
              key: SessionDetailSheet.notesTranscriptTabKey,
              label: 'Notes & Transcript',
              icon: Icons.notes_rounded,
              selected: selectedTab == _SessionDetailTab.notesAndTranscript,
              onTap: () => onSelect(_SessionDetailTab.notesAndTranscript),
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionDetailTabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SessionDetailTabButton({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: selected ? colors.surfaceLevel1 : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected
                  ? colors.brandPrimary.withValues(alpha: 0.45)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? colors.brandPrimary : colors.textMuted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? colors.textHeading : colors.textMuted,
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

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.9,
        color: colors.textMuted,
      ),
    );
  }
}

class _MetricGrid extends StatelessWidget {
  final RehearsalSession session;

  const _MetricGrid({required this.session});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                label: 'DURATION',
                value: session.formattedDuration,
                icon: Icons.timer_outlined,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricTile(
                label: 'AVG PACE',
                value: '${session.averageWpm.round()} WPM',
                icon: Icons.speed_rounded,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                label: 'IN ZONE',
                value: '${session.paceConsistencyScore.round()}%',
                icon: Icons.track_changes_rounded,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricTile(
                label: 'PAUSES',
                value: '${session.pauseCount}',
                icon: Icons.pause_circle_outline_rounded,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.surfaceLevel2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.inputBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: colors.textMuted),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: colors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: colors.textHeading,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
