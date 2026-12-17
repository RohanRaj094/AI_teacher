import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/repositories/app_providers.dart';
import '../../features/ai_teacher/ai_teacher_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/documents/documents_screen.dart';
import '../../features/progress/progress_screen.dart';
import '../../features/quizzes/quiz_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/subjects/subjects_screen.dart';
import '../../shared/widgets/saas_shell.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final authRefresh = ValueNotifier<int>(0);
  ref.listen(authProvider, (_, _) => authRefresh.value++);
  ref.onDispose(authRefresh.dispose);

  return GoRouter(
    initialLocation: '/dashboard',
    refreshListenable: authRefresh,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;
      if (!auth.initialized) {
        return null;
      }
      if (!auth.isAuthenticated && loc != '/login') {
        return '/login';
      }
      if (auth.isAuthenticated && loc == '/login') {
        return '/dashboard';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) {
          final auth = ref.watch(authProvider);
          if (!auth.initialized) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return const LoginScreen();
        },
      ),
      ShellRoute(
        builder: (context, state, child) {
          final auth = ref.watch(authProvider);
          if (!auth.initialized) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return SaasShell(
            currentLocation: state.matchedLocation,
            child: child,
          );
        },
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => DashboardScreen(
              onNavigateSubjects: () => context.go('/subjects'),
              onNavigateDocuments: () => context.go('/materials'),
              onNavigateQuizzes: () => context.go('/quizzes'),
              onNavigateProgress: () => context.go('/progress'),
              onNavigateSettings: () => context.go('/settings'),
              onOpenLesson: (lessonId) async {
                await ref.read(activeLessonProvider.notifier).loadLesson(lessonId);
                if (context.mounted) context.go('/classroom/$lessonId');
              },
            ),
          ),
          GoRoute(
            path: '/subjects',
            builder: (context, state) => SubjectsScreen(
              onStartNewLesson: (topicId, level) async {
                final lessonId = await ref
                    .read(activeLessonProvider.notifier)
                    .createAndOpenLesson(topicId: topicId, learningLevel: level);
                if (lessonId != null && context.mounted) {
                  context.go('/classroom/$lessonId');
                }
              },
              onOpenExistingLesson: (lessonId) async {
                await ref.read(activeLessonProvider.notifier).loadLesson(lessonId);
                if (context.mounted) context.go('/classroom/$lessonId');
              },
            ),
          ),
          GoRoute(
            path: '/classroom',
            builder: (context, state) => AiTeacherScreen(
              onNavigateSubjects: () => context.go('/subjects'),
              onOpenQuizForTopic: (topicId, lessonId) =>
                  context.go('/quizzes?topicId=$topicId&lessonId=$lessonId'),
            ),
          ),
          GoRoute(
            path: '/classroom/:lessonId',
            builder: (context, state) {
              final lessonId = int.tryParse(state.pathParameters['lessonId'] ?? '');
              return AiTeacherScreen(
                lessonIdFromRoute: lessonId,
                onNavigateSubjects: () => context.go('/subjects'),
                onOpenQuizForTopic: (topicId, id) =>
                    context.go('/quizzes?topicId=$topicId&lessonId=$id'),
              );
            },
          ),
          GoRoute(
            path: '/materials',
            builder: (context, state) => const DocumentsScreen(),
          ),
          GoRoute(
            path: '/quizzes',
            builder: (context, state) {
              final topicId = int.tryParse(state.uri.queryParameters['topicId'] ?? '');
              final lessonId = int.tryParse(state.uri.queryParameters['lessonId'] ?? '');
              return QuizScreen(
                key: ValueKey('quiz_${topicId}_$lessonId'),
                initialTopicId: topicId,
                initialLessonId: lessonId,
              );
            },
          ),
          GoRoute(
            path: '/progress',
            builder: (context, state) => ProgressScreen(
              onOpenLesson: (lessonId) async {
                await ref.read(activeLessonProvider.notifier).loadLesson(lessonId);
                if (context.mounted) context.go('/classroom/$lessonId');
              },
            ),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      ),
    ],
  );
});
