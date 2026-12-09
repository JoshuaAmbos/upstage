import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/hud_colors.dart';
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

enum _AutoSaveState { idle, saving, saved }

class SessionDetailSheet extends ConsumerStatefulWidget {
  static const Key analysisTabKey = Key('session_detail_analysis_tab');
  static const Key notesTranscriptTabKey =
      Key('session_detail_notes_transcript_tab');
  static const Key reflectionNotesFieldKey =
      Key('session_detail_reflection_notes_field');
  static const Key copyTranscriptButtonKey =
      Key('session_detail_copy_transcript_button');
  static const Key transcriptToggleKey =
      Key('session_detail_transcript_toggle');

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
  late final SessionRepository _sessionRepository;
  late final TextEditingController _notesController;
  final FocusNode _notesFocusNode = FocusNode();

  _SessionDetailTab _selectedTab = _SessionDetailTab.analysis;
  _AutoSaveState _autoSaveState = _AutoSaveState.idle;
  bool _isTranscriptVisible = false;
  bool _copiedTranscript = false;
  Timer? _autoSaveTimer;
  Timer? _savedStatusTimer;
  Timer? _copiedResetTimer;
  late String _savedNotes;
  String? _inFlightNotes;

  @override
  void initState() {
    super.initState();
    _sessionRepository = ref.read(sessionRepositoryProvider);
    _savedNotes = (widget.session.reflectionNotes ?? '').trim();
    _notesController =
        TextEditingController(text: widget.session.reflectionNotes ?? '');
    _notesFocusNode.addListener(_onNotesFocusChanged);
  }

  void _onNotesFocusChanged() {
    if (!mounted) return;
    if (!_notesFocusNode.hasFocus) {
      unawaited(_flushNotes());
    }
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _savedStatusTimer?.cancel();
    _copiedResetTimer?.cancel();
    _notesFocusNode.removeListener(_onNotesFocusChanged);
    unawaited(_flushNotes(skipUiState: true));
    _notesFocusNode.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _onNotesChanged(String _) {
    _autoSaveTimer?.cancel();
    _savedStatusTimer?.cancel();
    final trimmed = _notesController.text.trim();
    if (trimmed == _savedNotes) {
      if (_autoSaveState != _AutoSaveState.idle && mounted) {
        setState(() => _autoSaveState = _AutoSaveState.idle);
      }
      return;
    }
    _autoSaveTimer = Timer(const Duration(milliseconds: 450), () {
      unawaited(_flushNotes());
    });
  }

  Future<void> _flushNotes({bool skipUiState = false}) async {
    _autoSaveTimer?.cancel();
    final trimmed = _notesController.text.trim();
    if (trimmed == _savedNotes || trimmed == _inFlightNotes) return;

    _inFlightNotes = trimmed;
    if (!skipUiState && mounted) {
      setState(() => _autoSaveState = _AutoSaveState.saving);
    }

    try {
      await _sessionRepository.updateReflectionNotes(
        sessionId: widget.session.id,
        reflectionNotes: trimmed.isEmpty ? null : trimmed,
      );
      _savedNotes = trimmed;
      if (_inFlightNotes == trimmed) {
        _inFlightNotes = null;
      }
      if (!skipUiState && mounted) {
        setState(() => _autoSaveState = _AutoSaveState.saved);
        _savedStatusTimer?.cancel();
        _savedStatusTimer = Timer(const Duration(seconds: 2), () {
          if (mounted && _autoSaveState == _AutoSaveState.saved) {
            setState(() => _autoSaveState = _AutoSaveState.idle);
          }
        });
      }
    } catch (_) {
      if (_inFlightNotes == trimmed) {
        _inFlightNotes = null;
      }
      if (!skipUiState && mounted) {
        setState(() => _autoSaveState = _AutoSaveState.idle);
      }
    }
  }

  void _selectTab(_SessionDetailTab tab) {
    if (_selectedTab == tab) return;
    HapticFeedback.selectionClick();
    if (tab == _SessionDetailTab.analysis) {
      _notesFocusNode.unfocus();
      unawaited(_flushNotes());
    }
    setState(() => _selectedTab = tab);
  }

  Future<void> _closeSheet() async {
    _notesFocusNode.unfocus();
    await _flushNotes(skipUiState: true);
    if (mounted) {
      Navigator.of(context).pop();
    }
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

  void _toggleTranscript() {
    HapticFeedback.selectionClick();
    setState(() => _isTranscriptVisible = !_isTranscriptVisible);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final telemetryAsync = ref.watch(sessionTelemetryProvider(widget.session.id));
    final transcript = widget.session.transcript?.trim() ?? '';
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return LayoutBuilder(
      builder: (context, constraints) {
        final media = MediaQuery.of(context);
        final maxAvailable = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : media.size.height - media.padding.vertical;
        final targetBodyHeight = math.max(
          160.0,
          math.min(520.0, maxAvailable - bottomInset - 168),
        );

        return Container(
          decoration: BoxDecoration(
            color: colors.surfaceLevel0,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: colors.surfaceLevel2)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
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
                                    widget.preset.title,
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
                                    '${widget.session.startLabel} • ${widget.preset.wpmRangeLabel}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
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
                            const SizedBox(width: 12),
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
                                  onPressed: _closeSheet,
                                ),
                              ),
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
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    height: targetBodyHeight,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (currentChild, previousChildren) {
                        return Stack(
                          alignment: Alignment.topCenter,
                          children: [
                            ...previousChildren,
                            ?currentChild,
                          ],
                        );
                      },
                      child: SingleChildScrollView(
                        key: ValueKey(_selectedTab),
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                        child: _selectedTab == _SessionDetailTab.analysis
                            ? _buildAnalysisTab(context, telemetryAsync)
                            : _buildNotesAndTranscriptTab(
                                context: context,
                                transcript: transcript,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
        _SessionMetricsCard(
          session: widget.session,
          preset: widget.preset,
        ),
        const SizedBox(height: 22),
        const _SectionLabel('PACING TIMELINE'),
        const SizedBox(height: 10),
        telemetryAsync.when(
          loading: () => Container(
            height: 148,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surfaceLevel1,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (_, _) => Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surfaceLevel1,
              borderRadius: BorderRadius.circular(18),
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
            if (_autoSaveState != _AutoSaveState.idle)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_autoSaveState == _AutoSaveState.saved) ...[
                    Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: colors.paceTarget,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    _autoSaveState == _AutoSaveState.saving
                        ? 'Saving...'
                        : 'Saved',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: _autoSaveState == _AutoSaveState.saved
                          ? colors.paceTarget
                          : colors.textMuted,
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 10),
        TextFormField(
          key: SessionDetailSheet.reflectionNotesFieldKey,
          controller: _notesController,
          focusNode: _notesFocusNode,
          maxLines: 7,
          minLines: 4,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(
            fontSize: 14,
            height: 1.45,
            color: colors.textPrimary,
          ),
          onChanged: _onNotesChanged,
          decoration: InputDecoration(
            hintText: 'Write reflections or reminders for your next run...',
            hintStyle: TextStyle(
              color: colors.textMuted.withValues(alpha: 0.75),
            ),
            filled: true,
            fillColor: colors.surfaceLevel1,
            contentPadding: const EdgeInsets.all(16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide(
                color: colors.brandPrimary.withValues(alpha: 0.45),
                width: 1.2,
              ),
            ),
          ),
        ),
        if (transcript.isNotEmpty) ...[
          const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(
                child: _SectionLabel('TRANSCRIPT'),
              ),
              if (_isTranscriptVisible) ...[
                _HeaderActionButton(
                  buttonKey: SessionDetailSheet.copyTranscriptButtonKey,
                  icon: _copiedTranscript
                      ? Icons.check_rounded
                      : Icons.copy_rounded,
                  label: _copiedTranscript ? 'Copied' : 'Copy',
                  accentColor:
                      _copiedTranscript ? colors.paceTarget : null,
                  onTap: () => _copyTranscript(transcript),
                ),
                const SizedBox(width: 8),
                _HeaderActionButton(
                  buttonKey: SessionDetailSheet.transcriptToggleKey,
                  icon: Icons.visibility_off_outlined,
                  label: 'Hide',
                  onTap: _toggleTranscript,
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (!_isTranscriptVisible)
            Material(
              color: colors.surfaceLevel1,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                key: SessionDetailSheet.transcriptToggleKey,
                borderRadius: BorderRadius.circular(18),
                onTap: _toggleTranscript,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 18,
                        color: colors.brandPrimary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Transcript hidden • Tap to show',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: colors.textPrimary,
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
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceLevel1,
                borderRadius: BorderRadius.circular(18),
              ),
              child: SelectableText(
                transcript,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.55,
                  color: colors.textPrimary,
                ),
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
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.surfaceLevel2, width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _UnderlineTabButton(
              key: SessionDetailSheet.analysisTabKey,
              label: 'Analysis',
              icon: Icons.insights_rounded,
              selected: selectedTab == _SessionDetailTab.analysis,
              onTap: () => onSelect(_SessionDetailTab.analysis),
            ),
          ),
          Expanded(
            child: _UnderlineTabButton(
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

class _UnderlineTabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _UnderlineTabButton({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? colors.brandPrimary : colors.textMuted,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? colors.textHeading : colors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 2.5,
            decoration: BoxDecoration(
              color: selected ? colors.brandPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderActionButton extends StatelessWidget {
  final Key buttonKey;
  final IconData icon;
  final String label;
  final Color? accentColor;
  final VoidCallback onTap;

  const _HeaderActionButton({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.onTap,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = accentColor ?? colors.textSecondary;

    return Material(
      color: colors.surfaceLevel1,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        key: buttonKey,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13.5, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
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

class _SessionMetricsCard extends StatelessWidget {
  final RehearsalSession session;
  final SpeechPreset preset;

  const _SessionMetricsCard({
    required this.session,
    required this.preset,
  });

  Color _paceColor(UpstageColors colors) {
    final wpm = session.averageWpm;
    if (wpm <= 0) return colors.textHeading;
    if (wpm > preset.rushThreshold || wpm > preset.maxWpm) {
      return AppColors.paceRushRed;
    }
    if (wpm < preset.minWpm) {
      return AppColors.paceSlowBlue;
    }
    return AppColors.paceTargetGreen;
  }

  Color _zoneColor(UpstageColors colors) {
    if (session.averageWpm <= 0) return colors.textHeading;
    final pct = session.paceConsistencyScore;
    if (pct >= 75) return AppColors.paceTargetGreen;
    if (pct >= 50) return AppColors.paceSlowBlue;
    return AppColors.paceRushRed;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _MetricCell(
                    label: 'Duration',
                    value: session.formattedDuration,
                    valueColor: colors.textHeading,
                  ),
                ),
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  color: colors.surfaceLevel2,
                ),
                Expanded(
                  child: _MetricCell(
                    label: 'Avg Pace',
                    value: '${session.averageWpm.round()} WPM',
                    valueColor: _paceColor(colors),
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            color: colors.surfaceLevel2,
          ),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _MetricCell(
                    label: 'In Zone',
                    value: '${session.paceConsistencyScore.round()}%',
                    valueColor: _zoneColor(colors),
                  ),
                ),
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  color: colors.surfaceLevel2,
                ),
                Expanded(
                  child: _MetricCell(
                    label: 'Pauses',
                    value: '${session.pauseCount}',
                    valueColor: colors.textHeading,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _MetricCell({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
