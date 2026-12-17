import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_teacher_app/data/models/lesson_models.dart';
import 'package:ai_teacher_app/data/repositories/app_providers.dart';
import 'package:ai_teacher_app/features/ai_teacher/ai_teacher_screen.dart';
import 'package:ai_teacher_app/features/auth/login_screen.dart';
import 'package:ai_teacher_app/features/whiteboard/whiteboard_panel.dart';

class _TestLessonNotifier extends ActiveLessonNotifier {
  final ActiveLessonState initialState;
  int retryCalls = 0;

  _TestLessonNotifier(this.initialState);

  @override
  ActiveLessonState build() => initialState;

  @override
  Future<void> loadLesson(int lessonId) async {}

  @override
  Future<void> retryLastAction() async {
    retryCalls += 1;
    state = state.copyWith(clearError: true, canRetry: false);
  }
}

void main() {
  testWidgets('LoginScreen renders Demo Student Sign-In and auth form', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI Teacher'), findsOneWidget);
    expect(find.text('Instant Demo Student Sign-In'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
  });

  testWidgets('WhiteboardPanel renders AI commands, supports arrow/formula tools, and saves',
      (tester) async {
    List<StudentStroke>? saved;
    final cmds = [
      AIWhiteboardCommand.fromJson({
        'type': 'line',
        'start': {'x': 0.1, 'y': 0.2},
        'end': {'x': 0.8, 'y': 0.2},
        'color': '#1E293B',
      }),
      AIWhiteboardCommand.fromJson({
        'type': 'arrow',
        'start': {'x': 0.2, 'y': 0.3},
        'end': {'x': 0.7, 'y': 0.3},
        'color': '#DC2626',
      }),
      AIWhiteboardCommand.fromJson({
        'type': 'formula',
        'position': {'x': 0.5, 'y': 0.5},
        'text': 'F = m * a',
        'color': '#7C2D12',
      }),
    ];

    AIWhiteboardCommand? tappedCmd;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 560,
            height: 480,
            child: WhiteboardPanel(
              aiCommands: cmds,
              initialStrokes: const [],
              onAiElementTapped: (c) => tappedCmd = c,
              onSave: (strokes) => saved = strokes,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Digital Whiteboard'), findsOneWidget);
    expect(find.text('Writing...'), findsOneWidget);
    await tester.tap(find.byTooltip('Finish Writing Instantly'));
    await tester.pump();
    expect(find.byTooltip('Replay AI Board Writing'), findsOneWidget);
    expect(find.byTooltip('Switch to White Board'), findsOneWidget);
    await tester.tap(find.byTooltip('Switch to White Board'));
    await tester.pump();
    expect(find.byTooltip('Switch to Smartboard Dark'), findsOneWidget);
    expect(find.byTooltip('Inspect Diagram (Click element to ask AI)'), findsOneWidget);
    await tester.tap(find.byTooltip('Inspect Diagram (Click element to ask AI)'));
    await tester.pump();
    expect(find.text('Click any box or formula to ask Prof. Aria!'), findsOneWidget);
    expect(tappedCmd, isNull);
    expect(find.byTooltip('Arrow'), findsOneWidget);
    expect(find.byTooltip('Formula Pill'), findsOneWidget);
    await tester.tap(find.byTooltip('Save Whiteboard'));
    await tester.pump();
    expect(saved, isNotNull);
  });

  testWidgets('AiTeacherScreen empty state renders cleanly across desktop, tablet, and mobile',
      (tester) async {
    for (final size in const [
      Size(1440, 900),
      Size(900, 800),
      Size(390, 844),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AiTeacherScreen(
                onNavigateSubjects: () {},
                onOpenQuizForTopic: (_, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('AI Teacher Classroom'), findsOneWidget);
      expect(find.text('Browse Subjects & Topics'), findsOneWidget);
    }
    await tester.binding.setSurfaceSize(null);
  });

  test('LessonDetailModel and WhiteboardSnapshotModel parse cleanly', () {
    final model = LessonDetailModel.fromJson({
      'id': 1,
      'topic_id': 1,
      'topic_name': 'Laws of Motion',
      'subject_name': 'Physics',
      'learning_level': 'Beginner',
      'title': 'Laws of Motion (Beginner)',
      'status': 'WAITING_TO_RESUME',
      'state': {
        'fsm_state': 'WAITING_TO_RESUME',
        'curriculum': [
          {
            'step_index': 0,
            'subtopic': 'Intro',
            'title': 'Intro',
            'learning_objective': 'Preview',
            'key_terms': ['Force'],
          }
        ],
        'current_subtopic': 'Intro',
        'current_step_index': 0,
        'total_steps': 1,
        'completed_steps': [],
        'pending_steps': [0],
        'last_completed_concept': '',
        'current_explanation': 'Forces change motion.',
      },
      'messages': [],
      'interruptions': [
        {
          'id': 1,
          'paused_subtopic': 'Intro',
          'paused_step_index': 0,
          'question_text': 'What is inertia?',
          'answer_text': 'Resistance to velocity change.',
          'followup_count': 1,
          'status': 'open',
        }
      ],
    });

    final snap = WhiteboardSnapshotModel.fromJson({
      'id': 10,
      'lesson_id': 1,
      'step_index': 0,
      'title': 'Force Balance',
      'student_strokes_json': [],
      'ai_commands_json': [
        {
          'type': 'line',
          'start': {'x': 0.1, 'y': 0.2},
          'end': {'x': 0.8, 'y': 0.2},
        }
      ],
      'created_at': '2026-12-12T10:00:00Z',
    });

    expect(model.state.fsmState, 'WAITING_TO_RESUME');
    expect(model.interruptions.length, 1);
    expect(model.interruptions.first.followupCount, 1);
    expect(snap.aiCommands.length, 1);
    expect(snap.aiCommands.first.type, 'line');
  });

  testWidgets('AiTeacherScreen renders mobile tabs, mistake hint/why_wrong, and true Retry action',
      (tester) async {
    final lesson = LessonDetailModel.fromJson({
      'id': 42,
      'topic_id': 1,
      'topic_name': 'Laws of Motion',
      'subject_name': 'Physics',
      'learning_level': 'Beginner',
      'title': 'Laws of Motion (Beginner)',
      'status': 'WAITING_TO_RESUME',
      'state': {
        'fsm_state': 'WAITING_TO_RESUME',
        'curriculum': [
          {
            'step_index': 0,
            'subtopic': 'Inertia',
            'title': 'First Law & Inertia',
            'learning_objective': 'Understand inertia',
            'key_terms': ['Inertia', 'Mass'],
          }
        ],
        'current_subtopic': 'Inertia',
        'current_step_index': 0,
        'total_steps': 1,
        'completed_steps': [],
        'pending_steps': [0],
        'last_completed_concept': '',
        'current_explanation': 'Objects keep doing what they are doing unless pushed.',
      },
      'messages': [
        {
          'id': 9,
          'lesson_id': 42,
          'sender': 'teacher',
          'message_type': 'check_feedback',
          'content': 'Almost there!',
          'step_index': 0,
          'created_at': '2026-12-16T10:00:00Z',
          'structured_payload_json': {
            'mode': 'check_feedback',
            'explanation': 'Not quite right yet.',
            'example_or_analogy': 'Compare an empty vs full cart.',
            'check_question': 'Which cart has more inertia?',
            'whiteboard_commands': [],
            'sources': [],
          },
        }
      ],
      'interruptions': [],
    });

    final fakeNotifier = _TestLessonNotifier(
      ActiveLessonState(
        lesson: lesson,
        error: 'Temporary network error',
        canRetry: true,
        lastCheckResult: {
          'is_correct': false,
          'feedback': 'Almost!',
          'why_wrong': 'Inertia depends on mass, not wheel color.',
          'hint': 'Think about which cart is heavier.',
          'can_retry': true,
          'attempt_number': 1,
        },
      ),
    );

    await tester.binding.setSurfaceSize(const Size(360, 740));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeLessonProvider.overrideWith(() => fakeNotifier),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: AiTeacherScreen(
              onNavigateSubjects: () {},
              onOpenQuizForTopic: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Lesson'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Chapters'), findsOneWidget);
    expect(find.text('Why: Inertia depends on mass, not wheel color.'), findsOneWidget);
    expect(find.text('Hint: Think about which cart is heavier.'), findsOneWidget);
    expect(find.text('Return to Paused Step'), findsOneWidget);
    expect(find.text('Continue to Next Chapter'), findsOneWidget);
    expect(find.text('Temporary network error'), findsWidgets);

    await tester.tap(find.text('Retry').first);
    await tester.pump();
    expect(fakeNotifier.retryCalls, 1);

    await tester.binding.setSurfaceSize(null);
  });
}
