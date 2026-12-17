import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/app_providers.dart';

class ProgressScreen extends ConsumerWidget {
  final Future<void> Function(int lessonId)? onOpenLesson;

  const ProgressScreen({super.key, this.onOpenLesson});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashAsync = ref.watch(dashboardProvider);
    final theme = Theme.of(context);

    return dashAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Failed to load progress: $e')),
      data: (dash) {
        final assessedTopics =
            dash.topicProgress.where((t) => t.quizAttemptsCount > 0).toList();

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Learning Progress & Analytics',
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                IconButton(
                  tooltip: 'Refresh statistics',
                  onPressed: () => ref.invalidate(dashboardProvider),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'All figures are computed directly from your stored lessons, interruptions, and quiz attempts.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),

            // Summary metrics
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _statChip(context, 'Topics Engaged', '${dash.topicProgress.length}'),
                _statChip(context, 'Lessons Completed', '${dash.lessonsCompleted}/${dash.lessonsStarted}'),
                _statChip(context, 'Completion Rate', '${dash.lessonCompletionRate}%'),
                _statChip(context, 'Average Quiz Accuracy', '${dash.averageQuizAccuracy}%'),
                _statChip(context, 'Weak Topics', '${dash.weakTopics.length}'),
              ],
            ),
            const SizedBox(height: 20),

            if (assessedTopics.isNotEmpty) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Topic Quiz Accuracy (%)',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 220,
                        child: BarChart(
                          BarChartData(
                            maxY: 100,
                            borderData: FlBorderData(show: false),
                            gridData: const FlGridData(show: true),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (val, meta) {
                                    final idx = val.toInt();
                                    if (idx < 0 || idx >= assessedTopics.length) {
                                      return const SizedBox.shrink();
                                    }
                                    final name = assessedTopics[idx].topicName;
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        name.length > 10 ? '${name.substring(0, 10)}…' : name,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            barGroups: [
                              for (int i = 0; i < assessedTopics.length; i++)
                                BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: assessedTopics[i].latestQuizAccuracy,
                                      width: 24,
                                      color: assessedTopics[i].isWeakTopic
                                          ? theme.colorScheme.error
                                          : theme.colorScheme.primary,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            Text(
              'Per-Topic Mastery & Recommendations',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            if (dash.topicProgress.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('No topic activity recorded yet. Start a lesson or take a quiz to track mastery.'),
                ),
              )
            else
              ...dash.topicProgress.map(
                (t) => Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              t.isWeakTopic ? Icons.warning_amber_rounded : Icons.verified_outlined,
                              color: t.isWeakTopic ? theme.colorScheme.error : Colors.green,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${t.topicName} (${t.subjectName})',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Lessons: ${t.lessonsCompleted}/${t.lessonsStarted} completed • '
                                    'Interruptions: ${t.interruptionCount} • '
                                    'Best Quiz: ${t.bestQuizAccuracy}% • ${t.recommendation}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Chip(
                              label: Text(t.masteryStatus.replaceAll('_', ' ')),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (onOpenLesson != null)
                              FilledButton.tonalIcon(
                                onPressed: () async {
                                  final lessonId = await ref
                                      .read(activeLessonProvider.notifier)
                                      .createAndOpenLesson(
                                        topicId: t.topicId,
                                        learningLevel: dash.preferredLevel,
                                      );
                                  if (lessonId != null) {
                                    await onOpenLesson!(lessonId);
                                  }
                                },
                                icon: Icon(
                                  t.isWeakTopic
                                      ? Icons.replay_circle_filled_outlined
                                      : Icons.play_circle_outline,
                                  size: 16,
                                ),
                                label: Text(t.isWeakTopic ? 'Revise Weak Topic' : 'Practice Again'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _statChip(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.labelSmall),
            const SizedBox(height: 4),
            Text(value, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}
