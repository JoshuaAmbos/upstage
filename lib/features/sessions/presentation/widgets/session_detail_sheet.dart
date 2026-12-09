import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../../../core/models/user_avatar.dart';
import '../../../../core/providers/app_preferences_provider.dart';
import '../../../../core/theme/hud_colors.dart';
import '../../../../core/widgets/pacing_spectrum_bar.dart';
import '../../../../core/widgets/speaker_avatar.dart';
import '../../../profiles/domain/speech_profile.dart';
import '../../domain/rehearsal_session.dart';
import '../../domain/session_coaching_analyzer.dart';
import '../providers/session_providers.dart';
import 'coaching_takeaways_card.dart';
import 'pacing_timeline_card.dart';

Future<void> showSessionDetailSheet({
  required BuildContext context,
  required RehearsalSession session,
  required SpeechProfile profile,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => SessionDetailSheet(
      session: session,
      profile: profile,
    ),
  );
}

class SessionDetailSheet extends ConsumerStatefulWidget {
  static const Key reflectionNotesFieldKey =
      Key('session_detail_reflection_notes_field');
  static const Key reflectionEditChipKey =
      Key('session_detail_reflection_edit_chip');
  static const Key copyTranscriptButtonKey =
      Key('session_detail_copy_transcript_button');
  static const Key shareSummaryButtonKey =
      Key('session_detail_share_summary_button');
  static const Key transcriptSpeakerBadgeKey =
      Key('session_detail_transcript_speaker_badge');

  final RehearsalSession session;
  final SpeechProfile profile;

  const SessionDetailSheet({
    super.key,
    required this.session,
    required this.profile,
  });

  @override
  ConsumerState<SessionDetailSheet> createState() => _SessionDetailSheetState();
}

class _SessionDetailSheetState extends ConsumerState<SessionDetailSheet> {
  late final TextEditingController _notesController;
  final FocusNode _notesFocusNode = FocusNode();
  bool _isSaving = false;
  bool _isNotesFocused = false;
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

  Future<void> _openSummaryCard({
    required UserAvatar userAvatar,
    required String speakerName,
    required String speakerInitial,
  }) {
    HapticFeedback.selectionClick();
    return showDialog<void>(
      context: context,
      builder: (_) => _SessionSummaryCardDialog(
        session: widget.session,
        profile: widget.profile,
        userAvatar: userAvatar,
        speakerName: speakerName,
        speakerInitial: speakerInitial,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final showTranscript = ref.watch(showTranscriptInSessionsProvider);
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
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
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
                              widget.profile.title,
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
                        key: SessionDetailSheet.shareSummaryButtonKey,
                        icon: Icon(
                          Icons.ios_share_rounded,
                          size: 20,
                          color: colors.textMuted,
                        ),
                        onPressed: () => _openSummaryCard(
                          userAvatar: userAvatar,
                          speakerName: speakerName,
                          speakerInitial: speakerInitial,
                        ),
                        tooltip: 'Summary Card',
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: colors.textMuted),
                        onPressed: () => Navigator.of(context).pop(),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottomInset),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceLevel2,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _MetricItem(
                        label: 'DURATION',
                        value: widget.session.formattedDuration,
                      ),
                    ),
                    Expanded(
                      child: _MetricItem(
                        label: 'AVG PACE',
                        value: '${widget.session.averageWpm.round()} WPM',
                      ),
                    ),
                    Expanded(
                      child: _MetricItem(
                        label: 'IN ZONE',
                        value:
                            '${widget.session.paceConsistencyScore.round()}%',
                      ),
                    ),
                    Expanded(
                      child: _MetricItem(
                        label: 'PAUSES',
                        value: '${widget.session.pauseCount}',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'PACING TIMELINE',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: colors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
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
                  profile: widget.profile,
                  durationSeconds: widget.session.actualDurationSeconds,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'COACHING TAKEAWAYS',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: colors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              CoachingTakeawaysCard(
                report: SessionCoachingAnalyzer.analyze(
                  session: widget.session,
                  profile: widget.profile,
                  points: telemetryAsync.value ?? const [],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'REFLECTION NOTES',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: colors.textMuted,
                      ),
                    ),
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
              const SizedBox(height: 8),
              TextFormField(
                key: SessionDetailSheet.reflectionNotesFieldKey,
                controller: _notesController,
                focusNode: _notesFocusNode,
                maxLines: 4,
                minLines: 3,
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
              if (showTranscript && transcript.isNotEmpty) ...[
                const SizedBox(height: 18),
                Row(
                  children: [
                    Text(
                      'TRANSCRIPT',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: colors.textMuted,
                      ),
                    ),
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
                const SizedBox(height: 8),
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
                        padding: const EdgeInsets.fromLTRB(14, 14, 48, 14),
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
                        child: Tooltip(
                          message:
                              _copiedTranscript ? 'Copied' : 'Copy transcript',
                          child: Material(
                            color: colors.surfaceLevel1.withValues(alpha: 0.92),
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
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ],
  ),
),
);
}
}

class _MetricItem extends StatelessWidget {
  final String label;
  final String value;

  const _MetricItem({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: colors.textMuted,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: colors.textHeading,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _SessionSummaryCardDialog extends StatefulWidget {
  final RehearsalSession session;
  final SpeechProfile profile;
  final UserAvatar userAvatar;
  final String speakerName;
  final String speakerInitial;

  const _SessionSummaryCardDialog({
    required this.session,
    required this.profile,
    required this.userAvatar,
    required this.speakerName,
    required this.speakerInitial,
  });

  @override
  State<_SessionSummaryCardDialog> createState() =>
      _SessionSummaryCardDialogState();
}

class _SessionSummaryCardDialogState extends State<_SessionSummaryCardDialog> {
  final GlobalKey _cardBoundaryKey = GlobalKey();
  bool _isSavingImage = false;

  String _formattedTextSummary() {
    return [
      'Upstage Rehearsal Summary',
      'Speaker: ${widget.speakerName}',
      'Profile: ${widget.profile.title}',
      'Date: ${widget.session.startLabel}',
      'Duration: ${widget.session.formattedDuration} | Avg Pace: ${widget.session.averageWpm.round()} WPM | In Zone: ${widget.session.paceConsistencyScore.round()}% | Pauses: ${widget.session.pauseCount}',
    ].join('\n');
  }

  Future<void> _copyTextSummary() async {
    await Clipboard.setData(ClipboardData(text: _formattedTextSummary()));
    HapticFeedback.selectionClick();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Rehearsal summary copied to clipboard.'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _saveCardImage() async {
    if (_isSavingImage) return;
    setState(() => _isSavingImage = true);
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        setState(() => _isSavingImage = false);
        return;
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        if (mounted) setState(() => _isSavingImage = false);
        return;
      }

      final docsDir = await getApplicationDocumentsDirectory();
      final cardsDir = Directory(p.join(docsDir.path, 'rehearsal_cards'));
      if (!await cardsDir.exists()) {
        await cardsDir.create(recursive: true);
      }
      final outFile = File(
        p.join(cardsDir.path, 'upstage_${widget.session.id}.png'),
      );
      await outFile.writeAsBytes(byteData.buffer.asUint8List(), flush: true);

      if (!mounted) return;
      setState(() => _isSavingImage = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Summary card image saved.'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSavingImage = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to save summary card image right now.'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Dialog(
      backgroundColor: colors.surfaceLevel1,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Rehearsal Card',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: colors.textHeading,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: colors.textMuted),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Close',
                ),
              ],
            ),
            const SizedBox(height: 10),
            RepaintBoundary(
              key: _cardBoundaryKey,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.brandPrimary,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SpeakerAvatar(
                          avatar: widget.userAvatar,
                          fallbackInitial: widget.speakerInitial,
                          radius: 22,
                          backgroundColor: Colors.white.withValues(alpha: 0.2),
                          foregroundColor: Colors.white,
                          borderColor: Colors.white.withValues(alpha: 0.45),
                          borderWidth: 1.5,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.speakerName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.profile.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withValues(alpha: 0.85),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'UPSTAGE',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    PacingSpectrumBar(
                      minWpm: widget.profile.minWpm,
                      maxWpm: widget.profile.maxWpm,
                      rushThreshold: widget.profile.rushThreshold,
                      height: 6,
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _SummaryCardStat(
                              label: 'DURATION',
                              value: widget.session.formattedDuration,
                            ),
                          ),
                          Expanded(
                            child: _SummaryCardStat(
                              label: 'AVG PACE',
                              value: '${widget.session.averageWpm.round()} WPM',
                            ),
                          ),
                          Expanded(
                            child: _SummaryCardStat(
                              label: 'IN ZONE',
                              value:
                                  '${widget.session.paceConsistencyScore.round()}%',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      widget.session.startLabel,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _copyTextSummary,
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: const Text('Copy Text'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isSavingImage ? null : _saveCardImage,
                    icon: _isSavingImage
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Save Card'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCardStat extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryCardStat({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: Colors.white.withValues(alpha: 0.78),
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
