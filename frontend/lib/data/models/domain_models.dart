class DocumentModel {
  final int id;
  final int? topicId;
  final String originalFilename;
  final int fileSizeBytes;
  final int pageCount;
  final int chunkCount;
  final String status;
  final DateTime createdAt;

  DocumentModel({
    required this.id,
    this.topicId,
    required this.originalFilename,
    required this.fileSizeBytes,
    required this.pageCount,
    required this.chunkCount,
    required this.status,
    required this.createdAt,
  });

  factory DocumentModel.fromJson(Map<String, dynamic> json) {
    return DocumentModel(
      id: json['id'] as int,
      topicId: json['topic_id'] as int?,
      originalFilename: json['original_filename'] as String,
      fileSizeBytes: json['file_size_bytes'] as int? ?? 0,
      pageCount: json['page_count'] as int? ?? 0,
      chunkCount: json['chunk_count'] as int? ?? 0,
      status: json['status'] as String? ?? 'indexed',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class QuizQuestionModel {
  final int id;
  final int questionIndex;
  final String questionType;
  final String prompt;
  final List<String> options;
  final String hint;

  QuizQuestionModel({
    required this.id,
    required this.questionIndex,
    required this.questionType,
    required this.prompt,
    required this.options,
    required this.hint,
  });

  factory QuizQuestionModel.fromJson(Map<String, dynamic> json) {
    return QuizQuestionModel(
      id: json['id'] as int,
      questionIndex: json['question_index'] as int,
      questionType: json['question_type'] as String? ?? 'mcq',
      prompt: json['prompt'] as String,
      options: (json['options_json'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
      hint: json['hint'] as String? ?? '',
    );
  }
}

class QuizModel {
  final int id;
  final int topicId;
  final String title;
  final String difficulty;
  final int totalQuestions;
  final List<QuizQuestionModel> questions;

  QuizModel({
    required this.id,
    required this.topicId,
    required this.title,
    required this.difficulty,
    required this.totalQuestions,
    required this.questions,
  });

  factory QuizModel.fromJson(Map<String, dynamic> json) {
    return QuizModel(
      id: json['id'] as int,
      topicId: json['topic_id'] as int,
      title: json['title'] as String,
      difficulty: json['difficulty'] as String? ?? 'Beginner',
      totalQuestions: json['total_questions'] as int? ?? 0,
      questions: (json['questions'] as List<dynamic>? ?? [])
          .map((q) => QuizQuestionModel.fromJson(q as Map<String, dynamic>))
          .toList(),
    );
  }
}

class QuestionEvaluationModel {
  final int questionId;
  final int questionIndex;
  final String prompt;
  final String studentAnswer;
  final String correctAnswer;
  final bool isCorrect;
  final double scoreAwarded;
  final String explanation;

  QuestionEvaluationModel({
    required this.questionId,
    required this.questionIndex,
    required this.prompt,
    required this.studentAnswer,
    required this.correctAnswer,
    required this.isCorrect,
    required this.scoreAwarded,
    required this.explanation,
  });

  factory QuestionEvaluationModel.fromJson(Map<String, dynamic> json) {
    return QuestionEvaluationModel(
      questionId: json['question_id'] as int,
      questionIndex: json['question_index'] as int,
      prompt: json['prompt'] as String,
      studentAnswer: json['student_answer'] as String? ?? '',
      correctAnswer: json['correct_answer'] as String? ?? '',
      isCorrect: json['is_correct'] as bool? ?? false,
      scoreAwarded: (json['score_awarded'] as num?)?.toDouble() ?? 0.0,
      explanation: json['explanation'] as String? ?? '',
    );
  }
}

class QuizAttemptModel {
  final int id;
  final int quizId;
  final double score;
  final double maxScore;
  final double accuracyPct;
  final List<QuestionEvaluationModel> feedback;

  QuizAttemptModel({
    required this.id,
    required this.quizId,
    required this.score,
    required this.maxScore,
    required this.accuracyPct,
    required this.feedback,
  });

  factory QuizAttemptModel.fromJson(Map<String, dynamic> json) {
    return QuizAttemptModel(
      id: json['id'] as int,
      quizId: json['quiz_id'] as int,
      score: (json['score'] as num).toDouble(),
      maxScore: (json['max_score'] as num).toDouble(),
      accuracyPct: (json['accuracy_pct'] as num).toDouble(),
      feedback: (json['feedback_json'] as List<dynamic>? ?? [])
          .map((f) => QuestionEvaluationModel.fromJson(f as Map<String, dynamic>))
          .toList(),
    );
  }
}

class TopicProgressModel {
  final int topicId;
  final String topicName;
  final String subjectName;
  final int lessonsStarted;
  final int lessonsCompleted;
  final double bestQuizAccuracy;
  final double latestQuizAccuracy;
  final int quizAttemptsCount;
  final int interruptionCount;
  final bool isWeakTopic;
  final String masteryStatus;
  final String recommendation;

  TopicProgressModel({
    required this.topicId,
    required this.topicName,
    required this.subjectName,
    required this.lessonsStarted,
    required this.lessonsCompleted,
    required this.bestQuizAccuracy,
    required this.latestQuizAccuracy,
    required this.quizAttemptsCount,
    required this.interruptionCount,
    required this.isWeakTopic,
    required this.masteryStatus,
    required this.recommendation,
  });

  factory TopicProgressModel.fromJson(Map<String, dynamic> json) {
    return TopicProgressModel(
      topicId: json['topic_id'] as int,
      topicName: json['topic_name'] as String,
      subjectName: json['subject_name'] as String,
      lessonsStarted: json['lessons_started'] as int? ?? 0,
      lessonsCompleted: json['lessons_completed'] as int? ?? 0,
      bestQuizAccuracy: (json['best_quiz_accuracy'] as num?)?.toDouble() ?? 0.0,
      latestQuizAccuracy: (json['latest_quiz_accuracy'] as num?)?.toDouble() ?? 0.0,
      quizAttemptsCount: json['quiz_attempts_count'] as int? ?? 0,
      interruptionCount: json['interruption_count'] as int? ?? 0,
      isWeakTopic: json['is_weak_topic'] as bool? ?? false,
      masteryStatus: json['mastery_status'] as String? ?? 'not_started',
      recommendation: json['recommendation'] as String? ?? '',
    );
  }
}

class DashboardModel {
  final String studentName;
  final String preferredLevel;
  final int totalSubjects;
  final int lessonsStarted;
  final int lessonsCompleted;
  final double lessonCompletionRate;
  final int totalQuizAttempts;
  final double averageQuizAccuracy;
  final int totalInterruptionsHandled;
  final int uploadedDocumentsCount;
  final List<Map<String, dynamic>> recentLessons;
  final List<TopicProgressModel> weakTopics;
  final List<TopicProgressModel> topicProgress;
  final List<Map<String, dynamic>> recentQuizAttempts;

  DashboardModel({
    required this.studentName,
    required this.preferredLevel,
    required this.totalSubjects,
    required this.lessonsStarted,
    required this.lessonsCompleted,
    required this.lessonCompletionRate,
    required this.totalQuizAttempts,
    required this.averageQuizAccuracy,
    required this.totalInterruptionsHandled,
    required this.uploadedDocumentsCount,
    required this.recentLessons,
    required this.weakTopics,
    required this.topicProgress,
    required this.recentQuizAttempts,
  });

  factory DashboardModel.fromJson(Map<String, dynamic> json) {
    return DashboardModel(
      studentName: json['student_name'] as String? ?? 'Student',
      preferredLevel: json['preferred_level'] as String? ?? 'Beginner',
      totalSubjects: json['total_subjects'] as int? ?? 0,
      lessonsStarted: json['lessons_started'] as int? ?? 0,
      lessonsCompleted: json['lessons_completed'] as int? ?? 0,
      lessonCompletionRate: (json['lesson_completion_rate'] as num?)?.toDouble() ?? 0.0,
      totalQuizAttempts: json['total_quiz_attempts'] as int? ?? 0,
      averageQuizAccuracy: (json['average_quiz_accuracy'] as num?)?.toDouble() ?? 0.0,
      totalInterruptionsHandled: json['total_interruptions_handled'] as int? ?? 0,
      uploadedDocumentsCount: json['uploaded_documents_count'] as int? ?? 0,
      recentLessons: (json['recent_lessons'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      weakTopics: (json['weak_topics'] as List<dynamic>? ?? [])
          .map((e) => TopicProgressModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      topicProgress: (json['topic_progress'] as List<dynamic>? ?? [])
          .map((e) => TopicProgressModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      recentQuizAttempts: (json['recent_quiz_attempts'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }
}
