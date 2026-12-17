import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/core_models.dart';
import '../../data/repositories/app_providers.dart';

class SubjectsScreen extends ConsumerStatefulWidget {
  final Future<void> Function(int topicId, String level) onStartNewLesson;
  final Future<void> Function(int lessonId) onOpenExistingLesson;

  const SubjectsScreen({
    super.key,
    required this.onStartNewLesson,
    required this.onOpenExistingLesson,
  });

  @override
  ConsumerState<SubjectsScreen> createState() => _SubjectsScreenState();
}

class _SubjectsScreenState extends ConsumerState<SubjectsScreen> {
  int? _selectedSubjectId;
  String _selectedLevel = 'Beginner';
  bool _creating = false;

  @override
  Widget build(BuildContext context) {
    final subjectsAsync = ref.watch(subjectsProvider);
    final lessonsAsync = ref.watch(lessonsListProvider);
    final theme = Theme.of(context);

    return subjectsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error loading subjects: $e')),
      data: (subjects) {
        if (subjects.isEmpty) {
          return const Center(child: Text('No subjects available.'));
        }
        final activeSubjectId = _selectedSubjectId ?? subjects.first.id;
        final activeSubject = subjects.firstWhere(
          (s) => s.id == activeSubjectId,
          orElse: () => subjects.first,
        );
        final topicsAsync = ref.watch(subjectTopicsProvider(activeSubject.id));
        final existingLessons = lessonsAsync.value ?? [];

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Subjects & Topics',
                        style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Select a subject, pick your learning level, and start or resume a guided lesson.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Beginner', label: Text('Beginner')),
                      ButtonSegment(value: 'Intermediate', label: Text('Intermediate')),
                      ButtonSegment(value: 'Advanced', label: Text('Advanced')),
                    ],
                    selected: {_selectedLevel},
                    onSelectionChanged: (s) => setState(() => _selectedLevel = s.first),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Subject selector chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: subjects.map((s) {
                    final selected = s.id == activeSubject.id;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('${s.name} (${s.topicCount})'),
                        selected: selected,
                        onSelected: (_) => setState(() => _selectedSubjectId = s.id),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
              Text(activeSubject.description, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 16),
              Expanded(
                child: topicsAsync.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Error loading topics: $e')),
                  data: (topics) => ListView.builder(
                    itemCount: topics.length,
                    itemBuilder: (ctx, i) {
                      final topic = topics[i];
                      final matchingLesson = existingLessons
                          .where((l) => l.topicId == topic.id && l.status != 'COMPLETED')
                          .toList();

                      return _TopicCard(
                        topic: topic,
                        selectedLevel: _selectedLevel,
                        creating: _creating,
                        existingLessonId:
                            matchingLesson.isNotEmpty ? matchingLesson.first.id : null,
                        existingStatus:
                            matchingLesson.isNotEmpty ? matchingLesson.first.status : null,
                        onStart: () async {
                          setState(() => _creating = true);
                          try {
                            await widget.onStartNewLesson(topic.id, _selectedLevel);
                          } finally {
                            if (mounted) setState(() => _creating = false);
                          }
                        },
                        onResume: matchingLesson.isNotEmpty
                            ? () => widget.onOpenExistingLesson(matchingLesson.first.id)
                            : null,
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TopicCard extends StatelessWidget {
  final TopicModel topic;
  final String selectedLevel;
  final bool creating;
  final int? existingLessonId;
  final String? existingStatus;
  final VoidCallback onStart;
  final VoidCallback? onResume;

  const _TopicCard({
    required this.topic,
    required this.selectedLevel,
    required this.creating,
    this.existingLessonId,
    this.existingStatus,
    required this.onStart,
    this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                    topic.name,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Chip(
                  label: Text('~${topic.estimatedMinutes} min'),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(topic.description),
            if (topic.defaultObjectives.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: topic.defaultObjectives
                    .map(
                      (o) => Chip(
                        label: Text(o, style: theme.textTheme.labelSmall),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (onResume != null) ...[
                  OutlinedButton.icon(
                    onPressed: creating ? null : onResume,
                    icon: const Icon(Icons.restore),
                    label: Text('Continue ($existingStatus)'),
                  ),
                  const SizedBox(width: 8),
                ],
                FilledButton.icon(
                  onPressed: creating ? null : onStart,
                  icon: const Icon(Icons.play_arrow),
                  label: Text('Start New ($selectedLevel)'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
