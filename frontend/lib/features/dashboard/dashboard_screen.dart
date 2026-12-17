import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/domain_models.dart';
import '../../data/repositories/app_providers.dart';

class DashboardScreen extends ConsumerWidget {
  final VoidCallback onNavigateSubjects;
  final VoidCallback onNavigateDocuments;
  final VoidCallback onNavigateQuizzes;
  final VoidCallback onNavigateProgress;
  final VoidCallback onNavigateSettings;
  final Future<void> Function(int lessonId) onOpenLesson;

  const DashboardScreen({
    super.key,
    required this.onNavigateSubjects,
    required this.onNavigateDocuments,
    required this.onNavigateQuizzes,
    required this.onNavigateProgress,
    required this.onNavigateSettings,
    required this.onOpenLesson,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashAsync = ref.watch(dashboardProvider);
    final subjectsAsync = ref.watch(subjectsProvider);
    final auth = ref.watch(authProvider);
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(dashboardProvider);
        ref.invalidate(subjectsProvider);
      },
      child: dashAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_off, size: 48, color: theme.colorScheme.error),
                const SizedBox(height: 12),
                Text('Could not load dashboard: $err', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => ref.invalidate(dashboardProvider),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (dash) {
          final resumable = dash.recentLessons
              .where((l) => l['status'] != 'COMPLETED')
              .toList();

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Welcome Banner
              Card(
                color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Welcome back, ${dash.studentName}',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (auth.isDemoUser) ...[
                                const SizedBox(width: 8),
                                Chip(
                                  label: const Text('Demo Mode'),
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor: theme.colorScheme.secondaryContainer,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Level: ${dash.preferredLevel} • Ask questions anytime during a lesson without losing your place.',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: onNavigateSubjects,
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Start New Lesson'),
                          ),
                          OutlinedButton.icon(
                            onPressed: onNavigateDocuments,
                            icon: const Icon(Icons.upload_file),
                            label: const Text('Upload PDF'),
                          ),
                          OutlinedButton.icon(
                            onPressed: onNavigateQuizzes,
                            icon: const Icon(Icons.quiz_outlined),
                            label: const Text('Take Quiz'),
                          ),
                          IconButton(
                            tooltip: 'Settings',
                            onPressed: onNavigateSettings,
                            icon: const Icon(Icons.settings_outlined),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Real KPI Grid
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _kpiCard(
                    context,
                    'Lessons Started',
                    '${dash.lessonsStarted}',
                    '${dash.lessonsCompleted} completed',
                    Icons.menu_book,
                  ),
                  _kpiCard(
                    context,
                    'Completion Rate',
                    '${dash.lessonCompletionRate.toStringAsFixed(0)}%',
                    'Across active topics',
                    Icons.check_circle_outline,
                  ),
                  _kpiCard(
                    context,
                    'Quiz Accuracy',
                    dash.totalQuizAttempts > 0
                        ? '${dash.averageQuizAccuracy.toStringAsFixed(1)}%'
                        : 'No attempts',
                    '${dash.totalQuizAttempts} quiz attempt(s)',
                    Icons.analytics_outlined,
                  ),
                  _kpiCard(
                    context,
                    'Interruptions Resolved',
                    '${dash.totalInterruptionsHandled}',
                    '${dash.uploadedDocumentsCount} PDF(s) indexed',
                    Icons.forum_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Continue Learning
              Text(
                'Continue Learning',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              if (resumable.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Icon(Icons.auto_stories_outlined,
                            size: 36, color: theme.colorScheme.primary),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'No active or paused lessons yet',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Pick a subject (e.g., Physics → Laws of Motion) to begin an interactive lesson.',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        FilledButton(
                          onPressed: onNavigateSubjects,
                          child: const Text('Browse Subjects'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...resumable.map(
                  (lesson) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Text('${(lesson['current_step_index'] as int) + 1}'),
                      ),
                      title: Text('${lesson['topic_name']} (${lesson['learning_level']})'),
                      subtitle: Text(
                        '${lesson['subject_name']} • Step ${(lesson['current_step_index'] as int) + 1}/${lesson['total_steps']} • ${lesson['current_subtopic']}',
                      ),
                      trailing: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Chip(
                            label: Text(lesson['status'].toString()),
                            visualDensity: VisualDensity.compact,
                          ),
                          FilledButton(
                            onPressed: () => onOpenLesson(lesson['id'] as int),
                            child: const Text('Resume'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              const SizedBox(height: 20),
              // Weak Topics & My Subjects side-by-side on wide screens
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 820;
                  final weakCard = _buildWeakTopicsSection(context, ref, dash);
                  final subjectsCard = _buildSubjectsSection(context, subjectsAsync);
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: weakCard),
                        const SizedBox(width: 16),
                        Expanded(child: subjectsCard),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      weakCard,
                      const SizedBox(height: 16),
                      subjectsCard,
                    ],
                  );
                },
              ),

              const SizedBox(height: 20),
              // Recent Quiz History
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Recent Quiz & Learning History',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  TextButton(
                    onPressed: onNavigateProgress,
                    child: const Text('View Full Analytics'),
                  ),
                ],
              ),
              if (dash.recentQuizAttempts.isEmpty && dash.recentLessons.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Your completed lessons and quiz scores will appear here automatically.'),
                  ),
                )
              else
                Card(
                  child: Column(
                    children: [
                      for (final q in dash.recentQuizAttempts)
                        ListTile(
                          leading: const Icon(Icons.assignment_turned_in_outlined),
                          title: Text(q['quiz_title'].toString()),
                          subtitle: Text('Topic: ${q['topic_name']}'),
                          trailing: Text(
                            '${q['accuracy_pct']}% (${q['score']}/${q['max_score']})',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      for (final l in dash.recentLessons.take(4))
                        ListTile(
                          leading: const Icon(Icons.history),
                          title: Text('${l['topic_name']} (${l['learning_level']})'),
                          subtitle: Text('Status: ${l['status']} • Interruptions: ${l['interruption_count']}'),
                          trailing: TextButton(
                            onPressed: () => onOpenLesson(l['id'] as int),
                            child: const Text('Open'),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _kpiCard(
    BuildContext context,
    String title,
    String value,
    String subtitle,
    IconData icon,
  ) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 230,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(title, style: theme.textTheme.labelMedium),
                  Icon(icon, size: 18, color: theme.colorScheme.primary),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(subtitle, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWeakTopicsSection(
    BuildContext context,
    WidgetRef ref,
    DashboardModel dash,
  ) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.trending_down, color: theme.colorScheme.error, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Weak Topics & Revision',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (dash.weakTopics.isEmpty)
              Text(
                'No weak topics flagged right now. Complete a quiz to identify revision targets.',
                style: theme.textTheme.bodySmall,
              )
            else
              ...dash.weakTopics.map(
                (t) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(t.topicName, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(t.recommendation),
                        trailing: Chip(
                          label: Text('${t.latestQuizAccuracy.toStringAsFixed(0)}%'),
                          backgroundColor: theme.colorScheme.errorContainer,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonalIcon(
                          onPressed: () async {
                            final lessonId = await ref
                                .read(activeLessonProvider.notifier)
                                .createAndOpenLesson(
                                  topicId: t.topicId,
                                  learningLevel: dash.preferredLevel,
                                );
                            if (lessonId != null) {
                              await onOpenLesson(lessonId);
                            }
                          },
                          icon: const Icon(Icons.replay_circle_filled_outlined, size: 16),
                          label: const Text('Revise Weak Topic'),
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

  Widget _buildSubjectsSection(
    BuildContext context,
    AsyncValue<List<dynamic>> subjectsAsync,
  ) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'My Subjects',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                TextButton(
                  onPressed: onNavigateSubjects,
                  child: const Text('Explore All'),
                ),
              ],
            ),
            subjectsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              ),
              error: (e, _) => Text('Failed to load subjects: $e'),
              data: (subjects) => Column(
                children: subjects
                    .take(4)
                    .map(
                      (s) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.book_outlined),
                        title: Text(s.name),
                        subtitle: Text('${s.topicCount} topic(s)'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: onNavigateSubjects,
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
