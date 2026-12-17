import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/lesson_models.dart';
import '../../data/repositories/app_providers.dart';
import '../voice/voice_controller.dart';
import '../whiteboard/whiteboard_panel.dart';

class AiTeacherScreen extends ConsumerStatefulWidget {
  final int? lessonIdFromRoute;
  final VoidCallback onNavigateSubjects;
  final void Function(int topicId, int lessonId) onOpenQuizForTopic;

  const AiTeacherScreen({
    super.key,
    this.lessonIdFromRoute,
    required this.onNavigateSubjects,
    required this.onOpenQuizForTopic,
  });

  @override
  ConsumerState<AiTeacherScreen> createState() => _AiTeacherScreenState();
}

class _AiTeacherScreenState extends ConsumerState<AiTeacherScreen> {
  final _questionCtrl = TextEditingController();
  final _checkAnsCtrl = TextEditingController();
  final _priorKnowledgeCtrl = TextEditingController();
  final _questionFocus = FocusNode();
  final _checkAnsFocus = FocusNode();
  final _scrollCtrl = ScrollController();

  int _mobileTab = 0; // 0 = Lesson, 1 = Chat, 2 = Chapters
  bool _showChaptersDesktop = false; // Maximize Live Stage + Chat by default, toggleable anytime
  bool _liveStageMode = true; // YouTube Live Class Stage (Board Hero + Live Chat Right)
  bool _showTeacherCam = true;
  bool _autoLecture = false;
  int _autoAdvanceSeconds = 0;
  Timer? _autoAdvanceTimer;
  double _chatWidthFraction = 0.34;
  int _conceptBeat = 0; // 0 = Concept, 1 = Example, 2 = Quick Check
  int? _lastTeacherMsgId;

  @override
  void initState() {
    super.initState();
    _syncRouteLesson();
  }

  @override
  void didUpdateWidget(covariant AiTeacherScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lessonIdFromRoute != widget.lessonIdFromRoute) {
      _syncRouteLesson();
    }
  }

  void _syncRouteLesson() {
    final routeId = widget.lessonIdFromRoute;
    if (routeId != null) {
      Future.microtask(() {
        ref.read(activeLessonProvider.notifier).loadLesson(routeId);
      });
    }
  }

  @override
  void dispose() {
    _autoAdvanceTimer?.cancel();
    _questionCtrl.dispose();
    _checkAnsCtrl.dispose();
    _priorKnowledgeCtrl.dispose();
    _questionFocus.dispose();
    _checkAnsFocus.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _cancelAutoAdvance() {
    _autoAdvanceTimer?.cancel();
    _autoAdvanceTimer = null;
    if (_autoAdvanceSeconds != 0 && mounted) {
      setState(() => _autoAdvanceSeconds = 0);
    }
  }

  void _scheduleAutoAdvanceIfNeeded(String fsmState) {
    _cancelAutoAdvance();
    if (!_autoLecture || fsmState != 'TEACHING') return;
    setState(() => _autoAdvanceSeconds = 8);
    _autoAdvanceTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final current = ref.read(activeLessonProvider);
      if (current.sending || current.lesson?.state.fsmState != 'TEACHING' || !_autoLecture) {
        _cancelAutoAdvance();
        return;
      }
      if (_autoAdvanceSeconds <= 1) {
        timer.cancel();
        setState(() => _autoAdvanceSeconds = 0);
        final turn = await ref.read(activeLessonProvider.notifier).nextStep();
        _scrollToBottom();
        await _maybeSpeakAndContinue(turn);
      } else {
        setState(() => _autoAdvanceSeconds -= 1);
      }
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _maybeSpeakAndContinue(Map<String, dynamic>? turn) async {
    if (turn == null) return;
    final voiceState = ref.read(voiceControllerProvider);
    if (voiceState.autoSpeak && !voiceState.isMuted) {
      final msg = turn['teacher_message'] as Map<String, dynamic>?;
      final text = msg?['content']?.toString() ?? '';
      if (text.isNotEmpty) {
        await ref.read(voiceControllerProvider.notifier).speak(text);
      }
    }
    final nextFsm = turn['fsm_state']?.toString() ?? '';
    _scheduleAutoAdvanceIfNeeded(nextFsm);
  }

  Future<void> _sendQuestion(String fsmState) async {
    _cancelAutoAdvance();
    final text = _questionCtrl.text.trim();
    if (text.isEmpty) return;

    await ref.read(voiceControllerProvider.notifier).stopSpeaking();
    _questionCtrl.clear();

    final notifier = ref.read(activeLessonProvider.notifier);
    Map<String, dynamic>? turn;
    if (fsmState == 'WAITING_TO_RESUME') {
      turn = await notifier.askFollowup(text);
    } else {
      turn = await notifier.interruptWithQuestion(text);
    }
    _scrollToBottom();
    await _maybeSpeakAndContinue(turn);
  }

  Future<void> _raiseHand() async {
    _cancelAutoAdvance();
    await ref.read(voiceControllerProvider.notifier).stopSpeaking();
    if (mounted) {
      if (MediaQuery.of(context).size.width < 768 && _mobileTab != 1) {
        setState(() => _mobileTab = 1);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _questionFocus.requestFocus();
        }
      });
    }
  }

  Future<void> _handleVoiceMic() async {
    _cancelAutoAdvance();
    final recognized =
        await ref.read(voiceControllerProvider.notifier).interruptSpeechAndListen();
    if (recognized != null && recognized.isNotEmpty) {
      _questionCtrl.text = recognized;
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeState = ref.watch(activeLessonProvider);
    final voiceState = ref.watch(voiceControllerProvider);
    final theme = Theme.of(context);

    if (activeState.loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final lesson = activeState.lesson;
    if (lesson == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.live_tv_rounded, size: 56, color: theme.colorScheme.primary),
                    const SizedBox(height: 12),
                    Text(
                      'AI Teacher Classroom',
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Select a subject and topic to join an interactive Live Class where the AI Teacher writes on the board, speaks, and answers doubts mid-lesson.',
                      textAlign: TextAlign.center,
                    ),
                    if (activeState.error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        activeState.error!,
                        style: TextStyle(color: theme.colorScheme.error),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: widget.onNavigateSubjects,
                      icon: const Icon(Icons.menu_book),
                      label: const Text('Browse Subjects & Topics'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final chaptersWidget = _ChaptersPanel(lesson: lesson);
    final whiteboardWidget = WhiteboardPanel(
      aiCommands: activeState.whiteboardCommands,
      initialStrokes: activeState.studentStrokes,
      subtitle: 'Chapter ${lesson.state.currentStepIndex + 1}: ${lesson.state.currentSubtopic}',
      onAiElementTapped: (cmd) async {
        final fsm = lesson.state.fsmState;
        if (activeState.sending || (fsm != 'TEACHING' && fsm != 'WAITING_TO_RESUME')) {
          return;
        }
        final label = (cmd.text != null && cmd.text!.trim().isNotEmpty)
            ? cmd.text!.trim()
            : 'this ${cmd.type} diagram';
        _cancelAutoAdvance();
        await ref.read(voiceControllerProvider.notifier).stopSpeaking();
        final notifier = ref.read(activeLessonProvider.notifier);
        final prompt = 'Can you explain "$label" from the whiteboard in detail?';
        final turn = fsm == 'WAITING_TO_RESUME'
            ? await notifier.askFollowup(prompt)
            : await notifier.interruptWithQuestion(prompt);
        _scrollToBottom();
        await _maybeSpeakAndContinue(turn);
      },
      stageOverlay: _showTeacherCam && MediaQuery.of(context).size.width >= 768
          ? _TeacherPipOverlay(
              fsmState: lesson.state.fsmState,
              isSpeaking: voiceState.isSpeaking,
              isWriting: activeState.sending,
              messageKey: lesson.messages.where((m) => m.sender == 'teacher').lastOrNull?.id ?? 0,
              onClose: () => setState(() => _showTeacherCam = false),
            )
          : null,
      onSave: (strokes) => ref.read(activeLessonProvider.notifier).saveWhiteboard(strokes),
      onLoadSnapshots: () =>
          ref.read(activeLessonProvider.notifier).loadWhiteboardSnapshots(),
      onApplySnapshot: (snap) =>
          ref.read(activeLessonProvider.notifier).applyWhiteboardSnapshot(snap),
    );
    final liveStageWidget = _buildLiveStagePanel(
      context,
      activeState,
      lesson,
      voiceState,
      whiteboardWidget,
    );
    final liveChatWidget = _buildLiveChatPanel(
      context,
      activeState,
      lesson,
      voiceState,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // Desktop YouTube-Live Stage Layout (>= 1060px)
        if (constraints.maxWidth >= 1060) {
          final chaptersWidth = _showChaptersDesktop ? 248.0 : 0.0;
          final usableWidth =
              (constraints.maxWidth - chaptersWidth - 34).clamp(620.0, 2200.0);
          final rightPanelWidth = (usableWidth * _chatWidthFraction).clamp(320.0, 520.0);

          return Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                if (_showChaptersDesktop) ...[
                  SizedBox(width: 242, child: chaptersWidget),
                  const SizedBox(width: 10),
                ],
                if (_liveStageMode) ...[
                  Expanded(child: liveStageWidget),
                  _buildResizeHandle(usableWidth),
                  SizedBox(width: rightPanelWidth, child: liveChatWidget),
                ] else ...[
                  Expanded(child: liveChatWidget),
                  _buildResizeHandle(usableWidth),
                  SizedBox(width: rightPanelWidth + 80, child: whiteboardWidget),
                ],
              ],
            ),
          );
        }

        // Tablet 2-Column Live Class (768..1059px)
        if (constraints.maxWidth >= 768) {
          return Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(flex: 6, child: liveStageWidget),
                const SizedBox(width: 10),
                Expanded(flex: 4, child: liveChatWidget),
              ],
            ),
          );
        }

        // Mobile Focused Layout (< 768px): Full-height switched tabs to prevent cramped overlap
        return Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(
                    value: 0,
                    icon: Icon(Icons.school_outlined, size: 15),
                    label: Text('Lesson'),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: Icon(Icons.forum_outlined, size: 15),
                    label: Text('Chat'),
                  ),
                  ButtonSegment(
                    value: 2,
                    icon: Icon(Icons.list_alt, size: 15),
                    label: Text('Chapters'),
                  ),
                ],
                selected: {_mobileTab.clamp(0, 2)},
                onSelectionChanged: (s) => setState(() => _mobileTab = s.first),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: IndexedStack(
                  index: _mobileTab.clamp(0, 2),
                  children: [liveStageWidget, liveChatWidget, chaptersWidget],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildResizeHandle(double usableWidth) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragUpdate: (details) {
          setState(() {
            final deltaFrac = -details.delta.dx / usableWidth;
            _chatWidthFraction = (_chatWidthFraction + deltaFrac).clamp(0.26, 0.50);
          });
        },
        child: Container(
          width: 12,
          alignment: Alignment.center,
          child: Container(
            width: 4,
            height: 48,
            decoration: BoxDecoration(
              color: Theme.of(context).dividerColor.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      ),
    );
  }

  /// Main YouTube-Live-style Stage: Broadcast bar + Big Whiteboard + Live Captions + Class Controls
  Widget _buildLiveStagePanel(
    BuildContext context,
    ActiveLessonState activeState,
    LessonDetailModel lesson,
    VoiceState voiceState,
    Widget whiteboardWidget,
  ) {
    final theme = Theme.of(context);
    final fsm = lesson.state.fsmState;
    final notifier = ref.read(activeLessonProvider.notifier);

    final latestTeacherMsg = lesson.messages.where((m) => m.sender == 'teacher').isNotEmpty
        ? lesson.messages.lastWhere((m) => m.sender == 'teacher')
        : null;
    if (latestTeacherMsg != null && latestTeacherMsg.id != _lastTeacherMsgId) {
      _lastTeacherMsgId = latestTeacherMsg.id;
      final isCheckFeedback = latestTeacherMsg.messageType == 'check_feedback';
      _conceptBeat = isCheckFeedback ? 2 : 0;
    }

    final hasAskedDiagnostic = lesson.messages.any((m) => m.messageType == 'diagnostic');
    final isDesktop = MediaQuery.of(context).size.width >= 1060;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Uncluttered Broadcast Top Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF0F172A),
            ),
            child: LayoutBuilder(
              builder: (context, barConstraints) {
                final compact = barConstraints.maxWidth < 420;
                return Row(
                  children: [
                    _LiveBroadcastBadge(fsmState: fsm, compact: compact),
                    const SizedBox(width: 8),
                    if (!compact) ...[
                      CircleAvatar(
                        radius: 13,
                        backgroundColor: const Color(0xFF2563EB),
                        child: Icon(
                          voiceState.isSpeaking ? Icons.graphic_eq : Icons.person,
                          size: 15,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Prof. Aria • ${lesson.topicName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            activeState.sending
                                ? 'Explaining & writing on board...'
                                : fsm == 'WAITING_TO_RESUME'
                                    ? 'Paused at Step ${lesson.state.currentStepIndex + 1} for your doubt'
                                    : 'Chapter ${lesson.state.currentStepIndex + 1}/${lesson.state.totalSteps}: ${lesson.state.currentSubtopic}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    if (_autoAdvanceSeconds > 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Chip(
                          label: Text(
                            'Auto ${_autoAdvanceSeconds}s',
                            style: const TextStyle(fontSize: 11),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    IconButton(
                      tooltip: voiceState.isSpeaking ? 'Stop Teacher Voice' : 'Replay Voice',
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        minimumSize: const Size(34, 34),
                        padding: const EdgeInsets.all(6),
                      ),
                      onPressed: () {
                        if (voiceState.isSpeaking) {
                          ref.read(voiceControllerProvider.notifier).stopSpeaking();
                        } else if (latestTeacherMsg != null) {
                          ref
                              .read(voiceControllerProvider.notifier)
                              .speak(latestTeacherMsg.content);
                        }
                      },
                      icon: Icon(
                        voiceState.isSpeaking ? Icons.stop_circle : Icons.volume_up,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Class Options',
                      padding: const EdgeInsets.all(6),
                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                      icon: const Icon(Icons.tune, color: Colors.white, size: 20),
                  onSelected: (choice) {
                    switch (choice) {
                      case 'chapters':
                        setState(() => _showChaptersDesktop = !_showChaptersDesktop);
                        break;
                      case 'auto_lecture':
                        final next = !_autoLecture;
                        setState(() => _autoLecture = next);
                        if (next) {
                          _scheduleAutoAdvanceIfNeeded(fsm);
                        } else {
                          _cancelAutoAdvance();
                        }
                        break;
                      case 'auto_speak':
                        ref.read(voiceControllerProvider.notifier).toggleAutoSpeak();
                        break;
                      case 'cam':
                        setState(() => _showTeacherCam = !_showTeacherCam);
                        break;
                      case 'layout':
                        setState(() => _liveStageMode = !_liveStageMode);
                        break;
                    }
                  },
                  itemBuilder: (ctx) => [
                    PopupMenuItem(
                      value: 'auto_speak',
                      child: Row(
                        children: [
                          Icon(
                            voiceState.autoSpeak ? Icons.check_box : Icons.check_box_outline_blank,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          const Text('Auto-Speak Explanations'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'auto_lecture',
                      child: Row(
                        children: [
                          Icon(
                            _autoLecture ? Icons.check_box : Icons.check_box_outline_blank,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          const Text('Auto-Advance Chapters'),
                        ],
                      ),
                    ),
                    if (MediaQuery.of(ctx).size.width >= 768)
                      PopupMenuItem(
                        value: 'cam',
                        child: Row(
                          children: [
                            Icon(
                              _showTeacherCam ? Icons.videocam : Icons.videocam_off,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Text(_showTeacherCam ? 'Hide Teacher Cam' : 'Show Teacher Cam'),
                          ],
                        ),
                      ),
                    if (isDesktop) ...[
                      PopupMenuItem(
                        value: 'chapters',
                        child: Row(
                          children: [
                            const Icon(Icons.list_alt, size: 18),
                            const SizedBox(width: 8),
                            Text(_showChaptersDesktop ? 'Hide Chapters' : 'Show Chapters'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'layout',
                        child: Row(
                          children: [
                            Icon(Icons.view_quilt_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Swap Board & Chat'),
                          ],
                        ),
                      ),
                    ],
                  ],
                  ),
                ],
                );
              },
            ),
          ),

          if (activeState.error != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: theme.colorScheme.errorContainer,
              child: Row(
                children: [
                  Icon(Icons.error_outline, size: 18, color: theme.colorScheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      activeState.error!,
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: activeState.sending
                        ? null
                        : () => ref.read(activeLessonProvider.notifier).retryLastAction(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),

          // Main Board Stage
          Expanded(child: whiteboardWidget),

          // YouTube-style Chapter Timeline Scrubber with Doubt Markers
          _ChapterTimelineBar(lesson: lesson),

          // Visual Concept-by-Concept AI Teacher Explainer Strip
          _ConceptExplainerBar(
            lesson: lesson,
            latestTeacherMsg: latestTeacherMsg,
            streamingText: activeState.streamingText,
            beatIndex: _conceptBeat,
            sending: activeState.sending,
            checkAnswerCtrl: _checkAnsCtrl,
            checkAnswerFocus: _checkAnsFocus,
            lastCheckResult: activeState.lastCheckResult,
            onSubmitCheckAnswer: () async {
              final ans = _checkAnsCtrl.text.trim();
              if (ans.isEmpty) return;
              _cancelAutoAdvance();
              _checkAnsCtrl.clear();
              await notifier.submitCheckAnswer(ans);
              _scrollToBottom();
            },
            onRetryFocus: () => _checkAnsFocus.requestFocus(),
            onSelectBeat: (idx, beatText) {
              setState(() => _conceptBeat = idx);
              if (voiceState.autoSpeak && !voiceState.isMuted && beatText.isNotEmpty) {
                ref.read(voiceControllerProvider.notifier).speak(beatText);
              }
            },
            actionBar: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (fsm == 'IDLE') ...[
                  TextField(
                    controller: _priorKnowledgeCtrl,
                    decoration: const InputDecoration(
                      hintText: 'What do you already know about this topic? (Optional)',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    onSubmitted: (_) async {
                      final prior = _priorKnowledgeCtrl.text;
                      _priorKnowledgeCtrl.clear();
                      final t = await notifier.startLesson(priorKnowledge: prior);
                      _scrollToBottom();
                      await _maybeSpeakAndContinue(t);
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (fsm == 'IDLE') ...[
                      FilledButton.icon(
                        onPressed: activeState.sending
                            ? null
                            : () async {
                                final prior = _priorKnowledgeCtrl.text;
                                _priorKnowledgeCtrl.clear();
                                final t = await notifier.startLesson(priorKnowledge: prior);
                                _scrollToBottom();
                                await _maybeSpeakAndContinue(t);
                              },
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Start Live Class'),
                      ),
                      if (!hasAskedDiagnostic)
                        OutlinedButton.icon(
                          onPressed: activeState.sending
                              ? null
                              : () async {
                                  final t = await notifier.askDiagnostic();
                                  _scrollToBottom();
                                  await _maybeSpeakAndContinue(t);
                                },
                          icon: const Icon(Icons.psychology_alt_outlined, size: 17),
                          label: const Text('Warm-up Question First'),
                        ),
                    ],
                    if (fsm == 'TEACHING') ...[
                      FilledButton.icon(
                        onPressed: activeState.sending
                            ? null
                            : () async {
                                _cancelAutoAdvance();
                                final t = await notifier.nextStep();
                                _scrollToBottom();
                                await _maybeSpeakAndContinue(t);
                              },
                        icon: const Icon(Icons.skip_next),
                        label: const Text('Next Chapter'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: activeState.sending ? null : _raiseHand,
                        icon: const Icon(Icons.pan_tool_outlined, size: 17),
                        label: const Text('Raise Hand / Ask Doubt'),
                      ),
                      OutlinedButton.icon(
                        onPressed: activeState.sending
                            ? null
                            : () async {
                                _cancelAutoAdvance();
                                final t = await notifier.simplifyStep();
                                _scrollToBottom();
                                await _maybeSpeakAndContinue(t);
                              },
                        icon: const Icon(Icons.lightbulb_outline, size: 17),
                        label: const Text('Simpler'),
                      ),
                      OutlinedButton.icon(
                        onPressed: activeState.sending
                            ? null
                            : () async {
                                _cancelAutoAdvance();
                                final t = await notifier.repeatStep();
                                _scrollToBottom();
                                await _maybeSpeakAndContinue(t);
                              },
                        icon: const Icon(Icons.refresh, size: 17),
                        label: const Text('Repeat'),
                      ),
                    ],
                    if (fsm == 'WAITING_TO_RESUME') ...[
                      FilledButton.icon(
                        onPressed: activeState.sending
                            ? null
                            : () async {
                                final t = await notifier.resumeLesson(stayOnStep: true);
                                _scrollToBottom();
                                await _maybeSpeakAndContinue(t);
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.secondary,
                          foregroundColor: theme.colorScheme.onSecondary,
                        ),
                        icon: const Icon(Icons.replay),
                        label: const Text('Return to Paused Step'),
                      ),
                      OutlinedButton.icon(
                        onPressed: activeState.sending
                            ? null
                            : () async {
                                final t = await notifier.resumeLesson(stayOnStep: false);
                                _scrollToBottom();
                                await _maybeSpeakAndContinue(t);
                              },
                        icon: const Icon(Icons.skip_next),
                        label: const Text('Continue to Next Chapter'),
                      ),
                    ],
                    if (fsm == 'COMPLETED')
                      FilledButton.icon(
                        onPressed: () => widget.onOpenQuizForTopic(lesson.topicId, lesson.id),
                        icon: const Icon(Icons.quiz),
                        label: const Text('Take Topic Quiz'),
                      ),
                    if (activeState.sending)
                      OutlinedButton.icon(
                        onPressed: notifier.cancelStreamingDisplay,
                        icon: const Icon(Icons.stop_circle_outlined, size: 17),
                        label: const Text('Stop'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// YouTube-style Live Class Chat & Doubt Panel
  Widget _buildLiveChatPanel(
    BuildContext context,
    ActiveLessonState activeState,
    LessonDetailModel lesson,
    VoiceState voiceState,
  ) {
    final theme = Theme.of(context);
    final fsm = lesson.state.fsmState;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
              border: Border(
                bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.3)),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.chat_bubble_outline, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Live Class Chat & Doubts',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${lesson.interruptions.length} doubt(s) handled • State preserved',
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
                _WsStatusPill(status: activeState.wsStatus),
              ],
            ),
          ),

          if (activeState.statusBanner != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.6),
              child: Text(
                activeState.statusBanner!,
                style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),

          if (voiceState.statusMessage != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.45),
              child: Text(voiceState.statusMessage!, style: theme.textTheme.labelSmall),
            ),

          if (activeState.error != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: theme.colorScheme.errorContainer,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      activeState.error!,
                      style: TextStyle(color: theme.colorScheme.onErrorContainer),
                    ),
                  ),
                  TextButton(
                    onPressed: activeState.sending
                        ? null
                        : () => ref.read(activeLessonProvider.notifier).retryLastAction(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),

          Expanded(
            child: lesson.messages.isEmpty && activeState.streamingText == null
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'Live transcript & your doubts will stream here once the class starts.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(12),
                    itemCount:
                        lesson.messages.length + (activeState.streamingText != null ? 1 : 0),
                    itemBuilder: (ctx, i) {
                      if (i == lesson.messages.length && activeState.streamingText != null) {
                        return _StreamingBubble(text: activeState.streamingText!);
                      }
                      return _MessageBubble(
                        message: lesson.messages[i],
                        onSpeak: (txt) =>
                            ref.read(voiceControllerProvider.notifier).speak(txt),
                      );
                    },
                  ),
          ),

          if (activeState.sending) const LinearProgressIndicator(minHeight: 3),

          if (fsm == 'TEACHING' || fsm == 'WAITING_TO_RESUME') ...[
            // 1-Click Quick Doubt & Clarification Chips
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: theme.dividerColor.withValues(alpha: 0.25)),
                ),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final prompt in (fsm == 'WAITING_TO_RESUME'
                        ? const [
                            'Give another real-life example',
                            'Can you explain that even simpler?',
                          ]
                        : const [
                            'Explain with a real-life example',
                            'Why does this happen?',
                            'Break down the formula',
                          ]))
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          label: Text(prompt, style: const TextStyle(fontSize: 11.5)),
                          onPressed: activeState.sending
                              ? null
                              : () {
                                  _questionCtrl.text = prompt;
                                  _sendQuestion(fsm);
                                },
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Speak doubt (pauses live class)',
                    onPressed: activeState.sending ? null : _handleVoiceMic,
                    icon: Icon(voiceState.isListening ? Icons.mic : Icons.mic_none, size: 19),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: _questionCtrl,
                      focusNode: _questionFocus,
                      decoration: InputDecoration(
                        hintText: fsm == 'WAITING_TO_RESUME'
                            ? 'Ask a follow-up doubt...'
                            : 'Ask a live doubt (pauses class)...',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                      ),
                      onChanged: (_) => _cancelAutoAdvance(),
                      onSubmitted: (_) => _sendQuestion(fsm),
                    ),
                  ),
                  const SizedBox(width: 6),
                  FilledButton(
                    onPressed: activeState.sending ? null : () => _sendQuestion(fsm),
                    child: Text(fsm == 'WAITING_TO_RESUME' ? 'Reply' : 'Ask'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LiveBroadcastBadge extends StatelessWidget {
  final String fsmState;
  final bool compact;
  const _LiveBroadcastBadge({required this.fsmState, this.compact = false});

  @override
  Widget build(BuildContext context) {
    Color bg;
    String label;
    IconData icon;
    switch (fsmState) {
      case 'TEACHING':
      case 'RESUMING':
        bg = const Color(0xFFDC2626);
        label = 'LIVE';
        icon = Icons.fiber_manual_record;
        break;
      case 'WAITING_TO_RESUME':
      case 'INTERRUPTED':
      case 'ANSWERING_QUESTION':
        bg = const Color(0xFFD97706);
        label = compact ? 'PAUSED' : 'PAUSED (DOUBT)';
        icon = Icons.pause_circle_filled;
        break;
      case 'COMPLETED':
        bg = const Color(0xFF16A34A);
        label = 'ENDED';
        icon = Icons.check_circle;
        break;
      default:
        bg = const Color(0xFF475569);
        label = 'STANDBY';
        icon = Icons.schedule;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _WsStatusPill extends StatelessWidget {
  final String status;
  const _WsStatusPill({required this.status});

  @override
  Widget build(BuildContext context) {
    final isConn = status == 'connected';
    final isReconn = status == 'reconnecting';
    final color = isConn
        ? Colors.green
        : isReconn
            ? Colors.orange
            : Colors.grey;
    final label = isConn
        ? 'Live'
        : isReconn
            ? 'Reconnecting'
            : 'REST';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _StreamingBubble extends StatelessWidget {
  final String text;
  const _StreamingBubble({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Prof. Aria • Live...',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(text.isEmpty ? 'Preparing explanation...' : text),
          ],
        ),
      ),
    );
  }
}

class _ChaptersPanel extends StatelessWidget {
  final LessonDetailModel lesson;

  const _ChaptersPanel({required this.lesson});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = lesson.state;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Class Chapters',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              '${lesson.subjectName} • ${lesson.learningLevel}',
              style: theme.textTheme.labelSmall,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: state.totalSteps > 0
                  ? state.completedSteps.length / state.totalSteps
                  : 0.0,
              borderRadius: BorderRadius.circular(4),
            ),
            const Divider(height: 18),
            Expanded(
              child: ListView(
                children: [
                  for (final step in state.curriculum)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: step.stepIndex == state.currentStepIndex
                            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
                            : theme.colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: step.stepIndex == state.currentStepIndex
                              ? theme.colorScheme.primary
                              : Colors.transparent,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            state.completedSteps.contains(step.stepIndex)
                                ? Icons.check_circle
                                : step.stepIndex == state.currentStepIndex
                                    ? Icons.play_circle_filled
                                    : Icons.radio_button_unchecked,
                            size: 18,
                            color: state.completedSteps.contains(step.stepIndex)
                                ? Colors.green
                                : step.stepIndex == state.currentStepIndex
                                    ? theme.colorScheme.primary
                                    : Colors.grey,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '0${step.stepIndex + 1} • ${step.subtopic}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(step.title, style: theme.textTheme.bodySmall),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (lesson.interruptions.isNotEmpty) ...[
                    const Divider(height: 20),
                    Text(
                      'Doubt Timestamps (${lesson.interruptions.length})',
                      style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    for (final intr in lesson.interruptions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '• Ch 0${intr.pausedStepIndex + 1}: "${intr.questionText}" (${intr.status}, +${intr.followupCount} follow-ups)',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ConversationMessageModel message;
  final ValueChanged<String> onSpeak;

  const _MessageBubble({
    required this.message,
    required this.onSpeak,
  });

  @override
  Widget build(BuildContext context) {
    final isStudent = message.sender == 'student';
    final theme = Theme.of(context);
    final payload = message.structuredPayload;
    final reminder = payload?['resume_reminder']?.toString() ?? '';
    final title = payload?['title']?.toString() ?? '';
    final timeStr =
        '${message.createdAt.hour.toString().padLeft(2, '0')}:${message.createdAt.minute.toString().padLeft(2, '0')}';

    return Align(
      alignment: isStudent ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isStudent
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    isStudent
                        ? 'You (${message.messageType == 'interruption' ? 'Doubt' : 'Follow-up'})'
                        : 'Prof. Aria • ${title.isNotEmpty ? title : message.messageType}',
                    style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(timeStr, style: theme.textTheme.labelSmall),
                    if (!isStudent) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: const Icon(Icons.volume_up_outlined, size: 15),
                        tooltip: 'Read aloud',
                        onPressed: () => onSpeak(message.content),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (reminder.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  reminder,
                  style: const TextStyle(
                    color: Color(0xFF166534),
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 4),
            SelectableText(message.content, style: theme.textTheme.bodySmall),
            if (message.sources.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: message.sources
                    .map(
                      (s) => Chip(
                        avatar: const Icon(Icons.description_outlined, size: 13),
                        label: Text(
                          '${s['document_name']} (p.${s['page_number']})',
                          style: theme.textTheme.labelSmall,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TeacherPipOverlay extends StatefulWidget {
  final String fsmState;
  final bool isSpeaking;
  final bool isWriting;
  final int messageKey;
  final VoidCallback onClose;

  const _TeacherPipOverlay({
    required this.fsmState,
    required this.isSpeaking,
    required this.isWriting,
    required this.messageKey,
    required this.onClose,
  });

  @override
  State<_TeacherPipOverlay> createState() => _TeacherPipOverlayState();
}

class _TeacherPipOverlayState extends State<_TeacherPipOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  bool _recentDelivery = false;
  Timer? _deliveryTimer;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();
    if (widget.messageKey > 0) {
      _triggerDeliveryBurst();
    }
  }

  @override
  void didUpdateWidget(covariant _TeacherPipOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.messageKey != widget.messageKey && widget.messageKey > 0) {
      _triggerDeliveryBurst();
    }
  }

  void _triggerDeliveryBurst() {
    _deliveryTimer?.cancel();
    setState(() => _recentDelivery = true);
    _deliveryTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _recentDelivery = false);
    });
  }

  @override
  void dispose() {
    _deliveryTimer?.cancel();
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.isSpeaking || widget.isWriting || _recentDelivery;
    final isPaused = widget.fsmState == 'WAITING_TO_RESUME';
    final statusLabel = widget.isWriting
        ? 'Writing on Board'
        : widget.isSpeaking || _recentDelivery
            ? 'Explaining'
            : isPaused
                ? 'Listening to Doubt'
                : 'Live Ready';

    return Material(
      elevation: 10,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      color: const Color(0xFF0B1324),
      child: Container(
        width: 184,
        height: 152,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active
                ? const Color(0xFF60A5FA)
                : isPaused
                    ? const Color(0xFFFBBF24)
                    : const Color(0xFF334155),
            width: 1.8,
          ),
        ),
        child: Stack(
          children: [
            // Animated Teacher Figure inside studio webcam frame
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _animCtrl,
                builder: (_, _) => CustomPaint(
                  painter: _TeacherFigurePainter(
                    phase: _animCtrl.value,
                    isExplaining: active,
                    isListening: isPaused,
                  ),
                ),
              ),
            ),
            // Top CAM indicator & close button
            Positioned(
              left: 8,
              right: 6,
              top: 6,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: active ? const Color(0xFFEF4444) : const Color(0xFF22C55E),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'PROF. ARIA',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: widget.onClose,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close, size: 13, color: Colors.white70),
                    ),
                  ),
                ],
              ),
            ),
            // Bottom overlay status pill + voice bars
            Positioned(
              left: 8,
              right: 8,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          color: active
                              ? const Color(0xFF93C5FD)
                              : isPaused
                                  ? const Color(0xFFFDE68A)
                                  : Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (active)
                      AnimatedBuilder(
                        animation: _animCtrl,
                        builder: (_, _) => Row(
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(4, (i) {
                            final h = 4 +
                                7 *
                                    (0.5 +
                                        0.5 *
                                            math.sin((_animCtrl.value * 4 * math.pi) + i * 1.1));
                            return Container(
                              width: 2.5,
                              height: h,
                              margin: const EdgeInsets.only(left: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF60A5FA),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            );
                          }),
                        ),
                      ),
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

class _TeacherFigurePainter extends CustomPainter {
  final double phase;
  final bool isExplaining;
  final bool isListening;

  _TeacherFigurePainter({
    required this.phase,
    required this.isExplaining,
    required this.isListening,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Studio video backdrop gradient + soft ambient spotlight
    final bgRect = Offset.zero & size;
    canvas.drawRect(
      bgRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF172554), Color(0xFF0F172A), Color(0xFF042F2E)],
        ).createShader(bgRect),
    );

    canvas.drawCircle(
      Offset(w * 0.5, h * 0.44),
      w * 0.42,
      Paint()
        ..color = (isExplaining ? const Color(0xFF3B82F6) : const Color(0xFF14B8A6))
            .withValues(alpha: 0.14),
    );

    // Subtle breathing / head nod offsets
    final breathe = math.sin(phase * 2 * math.pi) * 1.6;
    final headTilt = isExplaining
        ? math.sin(phase * 4 * math.pi) * 1.4
        : isListening
            ? 2.2
            : 0.0;
    final cx = w * 0.50;
    final torsoTop = h * 0.62 + breathe * 0.6;

    // 2. Back hair layer
    final hairPaint = Paint()..color = const Color(0xFF1E1B4B);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, h * 0.42 + breathe),
          width: w * 0.34,
          height: h * 0.40,
        ),
        const Radius.circular(26),
      ),
      hairPaint,
    );

    // 3. Teacher blazer / shoulders & white shirt collar
    final blazerPaint = Paint()..color = const Color(0xFF1D4ED8);
    final shoulderPath = Path()
      ..moveTo(cx - w * 0.34, h + 4)
      ..quadraticBezierTo(cx - w * 0.30, torsoTop, cx - w * 0.12, torsoTop - 4)
      ..lineTo(cx + w * 0.12, torsoTop - 4)
      ..quadraticBezierTo(cx + w * 0.30, torsoTop, cx + w * 0.34, h + 4)
      ..close();
    canvas.drawPath(shoulderPath, blazerPaint);

    // Inner V-neck white shirt
    final shirtPath = Path()
      ..moveTo(cx - w * 0.09, torsoTop - 4)
      ..lineTo(cx, torsoTop + h * 0.22)
      ..lineTo(cx + w * 0.09, torsoTop - 4)
      ..close();
    canvas.drawPath(shirtPath, Paint()..color = const Color(0xFFF8FAFC));

    // Neck
    final skinPaint = Paint()..color = const Color(0xFFF3C6A5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, torsoTop - 5),
          width: w * 0.11,
          height: h * 0.14,
        ),
        const Radius.circular(6),
      ),
      skinPaint,
    );

    // 4. Head
    final headCenter = Offset(cx + headTilt * 0.5, h * 0.39 + breathe);
    final headW = w * 0.27;
    final headH = h * 0.34;
    canvas.drawOval(
      Rect.fromCenter(center: headCenter, width: headW, height: headH),
      skinPaint,
    );

    // Front hair bangs
    final bangs = Path()
      ..moveTo(headCenter.dx - headW * 0.52, headCenter.dy - headH * 0.08)
      ..quadraticBezierTo(
        headCenter.dx - headW * 0.15,
        headCenter.dy - headH * 0.62,
        headCenter.dx + headW * 0.52,
        headCenter.dy - headH * 0.10,
      )
      ..quadraticBezierTo(
        headCenter.dx + headW * 0.10,
        headCenter.dy - headH * 0.34,
        headCenter.dx - headW * 0.52,
        headCenter.dy - headH * 0.08,
      )
      ..close();
    canvas.drawPath(bangs, hairPaint);

    // 5. Eyes (blink briefly once per animation cycle)
    final isBlinking = phase > 0.90 && phase < 0.95;
    final eyeY = headCenter.dy - headH * 0.03;
    final eyeDx = headW * 0.20;
    final eyePaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    if (isBlinking) {
      canvas.drawLine(
        Offset(headCenter.dx - eyeDx - 3, eyeY),
        Offset(headCenter.dx - eyeDx + 3, eyeY),
        eyePaint,
      );
      canvas.drawLine(
        Offset(headCenter.dx + eyeDx - 3, eyeY),
        Offset(headCenter.dx + eyeDx + 3, eyeY),
        eyePaint,
      );
    } else {
      canvas.drawCircle(Offset(headCenter.dx - eyeDx, eyeY), 2.3, eyePaint);
      canvas.drawCircle(Offset(headCenter.dx + eyeDx, eyeY), 2.3, eyePaint);
    }

    // Teacher glasses
    final glassPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(headCenter.dx - eyeDx, eyeY), width: 12, height: 9),
        const Radius.circular(3),
      ),
      glassPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(headCenter.dx + eyeDx, eyeY), width: 12, height: 9),
        const Radius.circular(3),
      ),
      glassPaint,
    );
    canvas.drawLine(
      Offset(headCenter.dx - eyeDx + 6, eyeY),
      Offset(headCenter.dx + eyeDx - 6, eyeY),
      glassPaint,
    );

    // 6. Mouth (animated speaking mouth vs friendly smile)
    final mouthCenter = Offset(headCenter.dx, headCenter.dy + headH * 0.24);
    final mouthPaint = Paint()
      ..color = const Color(0xFF991B1B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    if (isExplaining) {
      final openH = 2.0 + 3.8 * (0.5 + 0.5 * math.sin(phase * 14 * math.pi));
      canvas.drawOval(
        Rect.fromCenter(center: mouthCenter, width: 8.5, height: openH),
        Paint()..color = const Color(0xFF991B1B),
      );
    } else {
      canvas.drawArc(
        Rect.fromCenter(center: mouthCenter.translate(0, -2), width: 10, height: 6),
        0.15,
        math.pi - 0.30,
        false,
        mouthPaint,
      );
    }

    // 7. Animated gesturing hand / teaching pointer when explaining
    if (isExplaining) {
      final gestureY = h * 0.72 + math.sin(phase * 6 * math.pi) * 6.0;
      final handCenter = Offset(cx + w * 0.24, gestureY);
      // Forearm sleeve
      canvas.drawLine(
        Offset(cx + w * 0.22, h * 0.88),
        handCenter,
        Paint()
          ..color = const Color(0xFF2563EB)
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round,
      );
      // Hand + stylus pointer
      canvas.drawCircle(handCenter, 4.8, skinPaint);
      canvas.drawLine(
        handCenter,
        handCenter.translate(-10, -13),
        Paint()
          ..color = const Color(0xFFFBBF24)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TeacherFigurePainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.isExplaining != isExplaining ||
      oldDelegate.isListening != isListening;
}

class _ChapterTimelineBar extends StatelessWidget {
  final LessonDetailModel lesson;

  const _ChapterTimelineBar({required this.lesson});

  @override
  Widget build(BuildContext context) {
    final steps = lesson.state.curriculum;
    if (steps.isEmpty) return const SizedBox.shrink();
    final completed = lesson.state.completedSteps.toSet();
    final currentIdx = lesson.state.currentStepIndex;
    final doubtSteps = lesson.interruptions.map((i) => i.pausedStepIndex).toSet();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: const Color(0xFF0F172A),
      child: Row(
        children: [
          for (int i = 0; i < steps.length; i++) ...[
            Expanded(
              child: Tooltip(
                message:
                    'Ch 0${i + 1}: ${steps[i].subtopic}${doubtSteps.contains(i) ? ' (Doubt asked)' : ''} — Click to inspect',
                child: InkWell(
                  onTap: () {
                    final step = steps[i];
                    showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text('Chapter 0${i + 1}: ${step.subtopic}'),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(step.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 8),
                            Text('Objective: ${step.learningObjective}'),
                            if (step.keyTerms.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: step.keyTerms
                                    .map((k) => Chip(label: Text(k), visualDensity: VisualDensity.compact))
                                    .toList(),
                              ),
                            ],
                          ],
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
                        ],
                      ),
                    );
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: completed.contains(i)
                                  ? const Color(0xFF22C55E)
                                  : i == currentIdx
                                      ? (lesson.state.fsmState == 'WAITING_TO_RESUME'
                                          ? const Color(0xFFF59E0B)
                                          : const Color(0xFFEF4444))
                                      : const Color(0xFF334155),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          if (doubtSteps.contains(i))
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFBBF24),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.black, width: 1),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (i < steps.length - 1) const SizedBox(width: 4),
          ],
        ],
      ),
    );
  }
}

class _ConceptExplainerBar extends StatelessWidget {
  final LessonDetailModel lesson;
  final ConversationMessageModel? latestTeacherMsg;
  final String? streamingText;
  final int beatIndex;
  final bool sending;
  final TextEditingController checkAnswerCtrl;
  final FocusNode checkAnswerFocus;
  final Map<String, dynamic>? lastCheckResult;
  final VoidCallback onSubmitCheckAnswer;
  final VoidCallback onRetryFocus;
  final void Function(int index, String beatText) onSelectBeat;
  final Widget actionBar;

  const _ConceptExplainerBar({
    required this.lesson,
    required this.latestTeacherMsg,
    required this.streamingText,
    required this.beatIndex,
    required this.sending,
    required this.checkAnswerCtrl,
    required this.checkAnswerFocus,
    required this.lastCheckResult,
    required this.onSubmitCheckAnswer,
    required this.onRetryFocus,
    required this.onSelectBeat,
    required this.actionBar,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final payload = latestTeacherMsg?.structuredPayload;
    final reminder = payload?['resume_reminder']?.toString() ?? '';
    final explanation = payload?['explanation']?.toString() ?? '';
    final example = payload?['example_or_analogy']?.toString() ?? '';
    final checkQ = payload?['check_question']?.toString() ?? '';

    final hasBeats = explanation.isNotEmpty || example.isNotEmpty || checkQ.isNotEmpty;
    final availableBeats = <(String, String, IconData)>[
      if (explanation.isNotEmpty) ('1. Core Concept', explanation, Icons.auto_stories_outlined),
      if (example.isNotEmpty) ('2. Real-Life Example', example, Icons.lightbulb_outline),
      if (checkQ.isNotEmpty) ('3. Quick Check', checkQ, Icons.help_outline),
    ];

    final safeIdx = availableBeats.isEmpty ? 0 : beatIndex.clamp(0, availableBeats.length - 1);
    final displayText = streamingText != null
        ? streamingText!
        : availableBeats.isNotEmpty
            ? availableBeats[safeIdx].$2
            : (latestTeacherMsg?.content ??
                'Press "Start Live Class" below. Prof. Aria will write on the Smartboard and break each concept down step by step.');

    final mq = MediaQuery.of(context).size;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: (mq.width < 768 ? mq.height * 0.40 : mq.height * 0.46).clamp(180.0, 440.0),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
          border: Border(
            top: BorderSide(color: theme.dividerColor.withValues(alpha: 0.3)),
          ),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          if (reminder.isNotEmpty && streamingText == null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                reminder,
                style: const TextStyle(
                  color: Color(0xFF166534),
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
          ],
          if (streamingText == null && hasBeats && availableBeats.length > 1) ...[
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (int i = 0; i < availableBeats.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              avatar: Icon(availableBeats[i].$3, size: 15),
                              label: Text(
                                availableBeats[i].$1,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              selected: safeIdx == i,
                              onSelected: (_) => onSelectBeat(i, availableBeats[i].$2),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (safeIdx < availableBeats.length - 1)
                  TextButton.icon(
                    onPressed: () => onSelectBeat(safeIdx + 1, availableBeats[safeIdx + 1].$2),
                    icon: const Icon(Icons.arrow_forward, size: 15),
                    label: const Text('Next Point', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 96),
            child: SingleChildScrollView(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 2, right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      streamingText != null
                          ? 'LIVE'
                          : availableBeats.isNotEmpty
                              ? 'TEACHER'
                              : 'READY',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Expanded(
                    child: SelectableText(
                      displayText,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.38),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (streamingText == null &&
              (lesson.state.fsmState == 'TEACHING' ||
                  lesson.state.fsmState == 'WAITING_TO_RESUME') &&
              ((availableBeats.isNotEmpty &&
                      availableBeats[safeIdx].$1 == '3. Quick Check') ||
                  lastCheckResult != null)) ...[
            if ((availableBeats.isNotEmpty &&
                    availableBeats[safeIdx].$1 == '3. Quick Check') ||
                lastCheckResult?['can_retry'] == true) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: checkAnswerCtrl,
                      focusNode: checkAnswerFocus,
                      decoration: InputDecoration(
                        hintText: lastCheckResult?['can_retry'] == true
                            ? 'Update your answer using the hint and retry...'
                            : 'Try answering Prof. Aria\'s quick check here...',
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      onSubmitted: (_) => onSubmitCheckAnswer(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: sending ? null : onSubmitCheckAnswer,
                    icon: Icon(
                      lastCheckResult?['can_retry'] == true
                          ? Icons.refresh
                          : Icons.fact_check_outlined,
                      size: 17,
                    ),
                    label: Text(
                      lastCheckResult?['can_retry'] == true
                          ? 'Submit Retry'
                          : 'Check Answer',
                    ),
                  ),
                ],
              ),
            ],
            if (lastCheckResult != null) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: lastCheckResult!['is_correct'] == true
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          lastCheckResult!['is_correct'] == true
                              ? Icons.check_circle
                              : Icons.tips_and_updates,
                          size: 16,
                          color: lastCheckResult!['is_correct'] == true
                              ? const Color(0xFF166534)
                              : const Color(0xFF92400E),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            lastCheckResult!['feedback']?.toString() ?? '',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: lastCheckResult!['is_correct'] == true
                                  ? const Color(0xFF166534)
                                  : const Color(0xFF92400E),
                            ),
                          ),
                        ),
                        if (lastCheckResult!['attempt_number'] != null)
                          Text(
                            'Try #${lastCheckResult!['attempt_number']}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF92400E),
                            ),
                          ),
                      ],
                    ),
                    if (lastCheckResult!['is_correct'] != true) ...[
                      if ((lastCheckResult!['why_wrong']?.toString() ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Why: ${lastCheckResult!['why_wrong']}',
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF92400E)),
                          ),
                        ),
                      if ((lastCheckResult!['hint']?.toString() ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            'Hint: ${lastCheckResult!['hint']}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ),
                      if (lastCheckResult!['can_retry'] == true)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: sending ? null : onRetryFocus,
                            icon: const Icon(Icons.edit, size: 14),
                            label: const Text('Retry Answer', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ],
          const SizedBox(height: 10),
          actionBar,
        ],
          ),
        ),
      ),
    );
  }
}
