import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/api_constants.dart';
import '../../data/models/core_models.dart';
import '../../data/models/domain_models.dart';
import '../../data/repositories/app_providers.dart';

class QuizScreen extends ConsumerStatefulWidget {
  final int? initialTopicId;
  final int? initialLessonId;

  const QuizScreen({
    super.key,
    this.initialTopicId,
    this.initialLessonId,
  });

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  int? _topicId;
  String _difficulty = 'Beginner';
  bool _generating = false;
  bool _submitting = false;
  QuizModel? _quiz;
  QuizAttemptModel? _attempt;
  final Map<int, String> _answers = {};
  final Set<int> _revealedHints = {};
  int _activeQuestionIdx = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _topicId = widget.initialTopicId;
  }

  Future<void> _generateQuiz() async {
    if (_topicId == null) return;
    setState(() {
      _generating = true;
      _error = null;
      _attempt = null;
      _answers.clear();
      _revealedHints.clear();
      _activeQuestionIdx = 0;
    });
    try {
      final data = await ref.read(apiClientProvider).post(
        '${ApiConstants.quizzes}/generate',
        body: {
          'topic_id': _topicId,
          if (widget.initialLessonId != null) 'lesson_id': widget.initialLessonId,
          'difficulty': _difficulty,
          'num_questions': 5,
        },
      );
      setState(() => _quiz = QuizModel.fromJson(data as Map<String, dynamic>));
    } catch (e) {
      setState(() => _error = 'Failed to generate quiz: $e');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _submitQuiz() async {
    if (_quiz == null) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final payload = <String, String>{};
      for (final q in _quiz!.questions) {
        payload[q.id.toString()] = _answers[q.id] ?? '';
      }
      final data = await ref.read(apiClientProvider).post(
        '${ApiConstants.quizzes}/${_quiz!.id}/submit',
        body: {'answers': payload},
      );
      ref.invalidate(dashboardProvider);
      setState(() => _attempt = QuizAttemptModel.fromJson(data as Map<String, dynamic>));
    } catch (e) {
      setState(() => _error = 'Submission failed: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subjectsAsync = ref.watch(subjectsProvider);
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Quiz & Topic Assessment',
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Test your understanding with mixed MCQ and short-answer questions. Scores update weak-topic analytics automatically.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: subjectsAsync.when(
              loading: () => const CircularProgressIndicator(),
              error: (e, _) => Text('Error: $e'),
              data: (subjects) {
                final topicOptions = <DropdownMenuItem<int>>[];
                for (final SubjectModel s in subjects) {
                  final topics = ref.watch(subjectTopicsProvider(s.id)).value ?? [];
                  for (final t in topics) {
                    topicOptions.add(
                      DropdownMenuItem(value: t.id, child: Text('${s.name} → ${t.name}')),
                    );
                  }
                }
                if (_topicId == null && topicOptions.isNotEmpty) {
                  _topicId = topicOptions.first.value;
                }

                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 320,
                      child: DropdownButtonFormField<int>(
                        initialValue:
                            topicOptions.any((o) => o.value == _topicId) ? _topicId : null,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Select Topic'),
                        items: topicOptions,
                        onChanged: (v) => setState(() => _topicId = v),
                      ),
                    ),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'Beginner', label: Text('Beginner')),
                        ButtonSegment(value: 'Intermediate', label: Text('Intermediate')),
                        ButtonSegment(value: 'Advanced', label: Text('Advanced')),
                      ],
                      selected: {_difficulty},
                      onSelectionChanged: (s) => setState(() => _difficulty = s.first),
                    ),
                    FilledButton.icon(
                      onPressed: _generating || _topicId == null ? null : _generateQuiz,
                      icon: const Icon(Icons.auto_awesome),
                      label: Text(_generating ? 'Generating...' : 'Generate Quiz'),
                    ),
                  ],
                );
              },
            ),
          ),
        ),

        if (_error != null) ...[
          const SizedBox(height: 12),
          Card(
            color: theme.colorScheme.errorContainer,
            child: Padding(padding: const EdgeInsets.all(12), child: Text(_error!)),
          ),
        ],

        if (_attempt != null) ...[
          const SizedBox(height: 16),
          Card(
            color: _attempt!.accuracyPct >= 70
                ? const Color(0xFFDCFCE7)
                : const Color(0xFFFEF3C7),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quiz Score: ${_attempt!.score}/${_attempt!.maxScore} (${_attempt!.accuracyPct.toStringAsFixed(1)}%)',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _attempt!.accuracyPct < 70
                        ? 'This topic has been flagged for revision in your Weak Topics dashboard.'
                        : 'Great performance! Topic mastery has been updated.',
                    style: const TextStyle(color: Colors.black87),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final fb in _attempt!.feedback)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          fb.isCorrect ? Icons.check_circle : Icons.cancel,
                          color: fb.isCorrect ? Colors.green : Colors.red,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Q${fb.questionIndex}: ${fb.prompt}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('Your answer: ${fb.studentAnswer.isEmpty ? "(blank)" : fb.studentAnswer}'),
                    Text('Expected answer: ${fb.correctAnswer}'),
                    const SizedBox(height: 4),
                    Text(
                      fb.explanation,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
        ] else if (_quiz != null) ...[
          const SizedBox(height: 16),
          Text(
            _quiz!.title,
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          // Question navigation pills
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (int i = 0; i < _quiz!.questions.length; i++)
                ChoiceChip(
                  label: Text(
                    'Q${i + 1}${(_answers[_quiz!.questions[i].id] ?? '').trim().isNotEmpty ? ' ✓' : ''}',
                  ),
                  selected: _activeQuestionIdx == i,
                  onSelected: (_) => setState(() => _activeQuestionIdx = i),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_quiz!.questions.isNotEmpty)
            Builder(
              builder: (context) {
                final q = _quiz!.questions[_activeQuestionIdx.clamp(0, _quiz!.questions.length - 1)];
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Question ${q.questionIndex} of ${_quiz!.questions.length}: ${q.prompt}',
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            if (q.hint.isNotEmpty)
                              TextButton.icon(
                                onPressed: () => setState(() {
                                  if (_revealedHints.contains(q.id)) {
                                    _revealedHints.remove(q.id);
                                  } else {
                                    _revealedHints.add(q.id);
                                  }
                                }),
                                icon: const Icon(Icons.lightbulb_outline, size: 16),
                                label: const Text('Hint'),
                              ),
                          ],
                        ),
                        if (_revealedHints.contains(q.id)) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text('Hint: ${q.hint}', style: theme.textTheme.bodySmall),
                          ),
                        ],
                        const SizedBox(height: 10),
                        if (q.questionType == 'mcq')
                          RadioGroup<String>(
                            groupValue: _answers[q.id],
                            onChanged: (val) {
                              if (val != null) setState(() => _answers[q.id] = val);
                            },
                            child: Column(
                              children: q.options
                                  .map(
                                    (opt) => RadioListTile<String>(
                                      value: opt,
                                      title: Text(opt),
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                  )
                                  .toList(),
                            ),
                          )
                        else
                          TextFormField(
                            key: ValueKey('short_ans_${q.id}'),
                            initialValue: _answers[q.id] ?? '',
                            maxLines: 3,
                            decoration: const InputDecoration(
                              hintText: 'Write your short explanation here...',
                            ),
                            onChanged: (val) => _answers[q.id] = val,
                          ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _activeQuestionIdx > 0
                                  ? () => setState(() => _activeQuestionIdx -= 1)
                                  : null,
                              icon: const Icon(Icons.arrow_back, size: 16),
                              label: const Text('Previous'),
                            ),
                            if (_activeQuestionIdx < _quiz!.questions.length - 1)
                              FilledButton.tonalIcon(
                                onPressed: () => setState(() => _activeQuestionIdx += 1),
                                icon: const Icon(Icons.arrow_forward, size: 16),
                                label: const Text('Next Question'),
                              )
                            else
                              FilledButton.icon(
                                onPressed: _submitting ? null : _submitQuiz,
                                icon: const Icon(Icons.check),
                                label: Text(_submitting ? 'Grading...' : 'Submit Quiz Answers'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ],
    );
  }
}
