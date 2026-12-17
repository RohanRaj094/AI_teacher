import 'dart:ui';

class NormalizedPoint {
  final double x;
  final double y;

  const NormalizedPoint(this.x, this.y);

  factory NormalizedPoint.fromJson(Map<String, dynamic> json) {
    return NormalizedPoint(
      (json['x'] as num).toDouble().clamp(0.0, 1.0),
      (json['y'] as num).toDouble().clamp(0.0, 1.0),
    );
  }

  Map<String, dynamic> toJson() => {'x': x, 'y': y};
}

class AIWhiteboardCommand {
  final String type;
  final NormalizedPoint? start;
  final NormalizedPoint? end;
  final NormalizedPoint? center;
  final NormalizedPoint? position;
  final double? radius;
  final double? width;
  final double? height;
  final String? text;
  final Color color;
  final double strokeWidth;
  final Color? fillColor;

  AIWhiteboardCommand({
    required this.type,
    this.start,
    this.end,
    this.center,
    this.position,
    this.radius,
    this.width,
    this.height,
    this.text,
    this.color = const Color(0xFF1E293B),
    this.strokeWidth = 2.0,
    this.fillColor,
  });

  factory AIWhiteboardCommand.fromJson(Map<String, dynamic> json) {
    return AIWhiteboardCommand(
      type: json['type'] as String? ?? 'text',
      start: json['start'] != null ? NormalizedPoint.fromJson(json['start']) : null,
      end: json['end'] != null ? NormalizedPoint.fromJson(json['end']) : null,
      center: json['center'] != null ? NormalizedPoint.fromJson(json['center']) : null,
      position: json['position'] != null ? NormalizedPoint.fromJson(json['position']) : null,
      radius: (json['radius'] as num?)?.toDouble(),
      width: (json['width'] as num?)?.toDouble(),
      height: (json['height'] as num?)?.toDouble(),
      text: json['text'] as String?,
      color: _parseHexColor(json['color'] as String?, const Color(0xFF1E293B)),
      strokeWidth: (json['stroke_width'] as num?)?.toDouble() ?? 2.0,
      fillColor: json['fill_color'] != null
          ? _parseHexColor(json['fill_color'] as String?, const Color(0xFFDBEAFE))
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'type': type,
      if (start != null) 'start': start!.toJson(),
      if (end != null) 'end': end!.toJson(),
      if (center != null) 'center': center!.toJson(),
      if (position != null) 'position': position!.toJson(),
      if (radius != null) 'radius': radius,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
      if (text != null) 'text': text,
      'color': _toHex(color),
      'stroke_width': strokeWidth,
      if (fillColor != null) 'fill_color': _toHex(fillColor!),
    };
  }

  static Color _parseHexColor(String? hex, Color fallback) {
    if (hex == null || !hex.startsWith('#')) return fallback;
    final clean = hex.substring(1);
    if (clean.length == 6) {
      final val = int.tryParse('FF$clean', radix: 16);
      if (val != null) return Color(val);
    }
    return fallback;
  }

  static String _toHex(Color c) {
    final argb = c.toARGB32();
    return '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
}

class StudentStroke {
  final String tool; // pen | eraser | line | rect | circle | text
  final Color color;
  final double strokeWidth;
  final List<NormalizedPoint> points;
  final String? text;

  StudentStroke({
    required this.tool,
    required this.color,
    required this.strokeWidth,
    required this.points,
    this.text,
  });

  factory StudentStroke.fromJson(Map<String, dynamic> json) {
    return StudentStroke(
      tool: json['tool'] as String? ?? 'pen',
      color: AIWhiteboardCommand._parseHexColor(
        json['color'] as String?,
        const Color(0xFF1E40AF),
      ),
      strokeWidth: (json['stroke_width'] as num?)?.toDouble() ?? 3.0,
      points: (json['points'] as List<dynamic>? ?? [])
          .map((p) => NormalizedPoint.fromJson(p as Map<String, dynamic>))
          .toList(),
      text: json['text'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'tool': tool,
        'color': AIWhiteboardCommand._toHex(color),
        'stroke_width': strokeWidth,
        'points': points.map((p) => p.toJson()).toList(),
        if (text != null) 'text': text,
      };
}

class CurriculumStepModel {
  final int stepIndex;
  final String subtopic;
  final String title;
  final String learningObjective;
  final List<String> keyTerms;

  CurriculumStepModel({
    required this.stepIndex,
    required this.subtopic,
    required this.title,
    required this.learningObjective,
    required this.keyTerms,
  });

  factory CurriculumStepModel.fromJson(Map<String, dynamic> json) {
    return CurriculumStepModel(
      stepIndex: json['step_index'] as int? ?? 0,
      subtopic: json['subtopic'] as String? ?? '',
      title: json['title'] as String? ?? '',
      learningObjective: json['learning_objective'] as String? ?? '',
      keyTerms: (json['key_terms'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
    );
  }
}

class LessonStateModel {
  final String fsmState;
  final List<CurriculumStepModel> curriculum;
  final String currentSubtopic;
  final int currentStepIndex;
  final int totalSteps;
  final List<int> completedSteps;
  final List<int> pendingSteps;
  final String lastCompletedConcept;
  final String currentExplanation;

  LessonStateModel({
    required this.fsmState,
    required this.curriculum,
    required this.currentSubtopic,
    required this.currentStepIndex,
    required this.totalSteps,
    required this.completedSteps,
    required this.pendingSteps,
    required this.lastCompletedConcept,
    required this.currentExplanation,
  });

  factory LessonStateModel.fromJson(Map<String, dynamic> json) {
    return LessonStateModel(
      fsmState: json['fsm_state'] as String? ?? 'IDLE',
      curriculum: (json['curriculum'] as List<dynamic>? ?? [])
          .map((e) => CurriculumStepModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      currentSubtopic: json['current_subtopic'] as String? ?? '',
      currentStepIndex: json['current_step_index'] as int? ?? 0,
      totalSteps: json['total_steps'] as int? ?? 0,
      completedSteps: (json['completed_steps'] as List<dynamic>? ?? [])
          .map((e) => (e as num).toInt())
          .toList(),
      pendingSteps: (json['pending_steps'] as List<dynamic>? ?? [])
          .map((e) => (e as num).toInt())
          .toList(),
      lastCompletedConcept: json['last_completed_concept'] as String? ?? '',
      currentExplanation: json['current_explanation'] as String? ?? '',
    );
  }
}

class ConversationMessageModel {
  final int id;
  final int lessonId;
  final String sender;
  final String messageType;
  final String content;
  final Map<String, dynamic>? structuredPayload;
  final List<Map<String, dynamic>> sources;
  final int stepIndex;
  final DateTime createdAt;

  ConversationMessageModel({
    required this.id,
    required this.lessonId,
    required this.sender,
    required this.messageType,
    required this.content,
    required this.structuredPayload,
    required this.sources,
    required this.stepIndex,
    required this.createdAt,
  });

  factory ConversationMessageModel.fromJson(Map<String, dynamic> json) {
    return ConversationMessageModel(
      id: json['id'] as int,
      lessonId: json['lesson_id'] as int,
      sender: json['sender'] as String,
      messageType: json['message_type'] as String? ?? 'teaching',
      content: json['content'] as String? ?? '',
      structuredPayload: json['structured_payload_json'] as Map<String, dynamic>?,
      sources: (json['sources_json'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      stepIndex: json['step_index'] as int? ?? 0,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class InterruptionRecordModel {
  final int id;
  final String pausedSubtopic;
  final int pausedStepIndex;
  final String questionText;
  final String answerText;
  final int followupCount;
  final String status;

  InterruptionRecordModel({
    required this.id,
    required this.pausedSubtopic,
    required this.pausedStepIndex,
    required this.questionText,
    required this.answerText,
    required this.followupCount,
    required this.status,
  });

  factory InterruptionRecordModel.fromJson(Map<String, dynamic> json) {
    return InterruptionRecordModel(
      id: json['id'] as int,
      pausedSubtopic: json['paused_subtopic'] as String? ?? '',
      pausedStepIndex: json['paused_step_index'] as int? ?? 0,
      questionText: json['question_text'] as String? ?? '',
      answerText: json['answer_text'] as String? ?? '',
      followupCount: json['followup_count'] as int? ?? 0,
      status: json['status'] as String? ?? 'open',
    );
  }
}

class LessonSummaryModel {
  final int id;
  final int topicId;
  final String topicName;
  final String subjectName;
  final String learningLevel;
  final String title;
  final String status;
  final int currentStepIndex;
  final int totalSteps;
  final String currentSubtopic;
  final int interruptionCount;
  final DateTime updatedAt;

  LessonSummaryModel({
    required this.id,
    required this.topicId,
    required this.topicName,
    required this.subjectName,
    required this.learningLevel,
    required this.title,
    required this.status,
    required this.currentStepIndex,
    required this.totalSteps,
    required this.currentSubtopic,
    required this.interruptionCount,
    required this.updatedAt,
  });

  factory LessonSummaryModel.fromJson(Map<String, dynamic> json) {
    return LessonSummaryModel(
      id: json['id'] as int,
      topicId: json['topic_id'] as int,
      topicName: json['topic_name'] as String? ?? '',
      subjectName: json['subject_name'] as String? ?? '',
      learningLevel: json['learning_level'] as String? ?? 'Beginner',
      title: json['title'] as String? ?? '',
      status: json['status'] as String? ?? 'IDLE',
      currentStepIndex: json['current_step_index'] as int? ?? 0,
      totalSteps: json['total_steps'] as int? ?? 0,
      currentSubtopic: json['current_subtopic'] as String? ?? '',
      interruptionCount: json['interruption_count'] as int? ?? 0,
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class LessonDetailModel {
  final int id;
  final int topicId;
  final String topicName;
  final String subjectName;
  final String learningLevel;
  final String title;
  final String status;
  final LessonStateModel state;
  final List<ConversationMessageModel> messages;
  final List<InterruptionRecordModel> interruptions;
  final List<AIWhiteboardCommand> latestAiCommands;
  final List<StudentStroke> latestStudentStrokes;

  LessonDetailModel({
    required this.id,
    required this.topicId,
    required this.topicName,
    required this.subjectName,
    required this.learningLevel,
    required this.title,
    required this.status,
    required this.state,
    required this.messages,
    required this.interruptions,
    required this.latestAiCommands,
    required this.latestStudentStrokes,
  });

  factory LessonDetailModel.fromJson(Map<String, dynamic> json) {
    final wb = json['latest_whiteboard'] as Map<String, dynamic>?;
    return LessonDetailModel(
      id: json['id'] as int,
      topicId: json['topic_id'] as int,
      topicName: json['topic_name'] as String? ?? '',
      subjectName: json['subject_name'] as String? ?? '',
      learningLevel: json['learning_level'] as String? ?? 'Beginner',
      title: json['title'] as String? ?? '',
      status: json['status'] as String? ?? 'IDLE',
      state: LessonStateModel.fromJson(json['state'] as Map<String, dynamic>),
      messages: (json['messages'] as List<dynamic>? ?? [])
          .map((m) => ConversationMessageModel.fromJson(m as Map<String, dynamic>))
          .toList(),
      interruptions: (json['interruptions'] as List<dynamic>? ?? [])
          .map((i) => InterruptionRecordModel.fromJson(i as Map<String, dynamic>))
          .toList(),
      latestAiCommands: wb != null
          ? (wb['ai_commands_json'] as List<dynamic>? ?? [])
              .map((c) => AIWhiteboardCommand.fromJson(c as Map<String, dynamic>))
              .toList()
          : [],
      latestStudentStrokes: wb != null
          ? (wb['student_strokes_json'] as List<dynamic>? ?? [])
              .map((s) => StudentStroke.fromJson(s as Map<String, dynamic>))
              .toList()
          : [],
    );
  }
}

class WhiteboardSnapshotModel {
  final int id;
  final int lessonId;
  final int stepIndex;
  final String title;
  final List<StudentStroke> studentStrokes;
  final List<AIWhiteboardCommand> aiCommands;
  final DateTime createdAt;

  WhiteboardSnapshotModel({
    required this.id,
    required this.lessonId,
    required this.stepIndex,
    required this.title,
    required this.studentStrokes,
    required this.aiCommands,
    required this.createdAt,
  });

  factory WhiteboardSnapshotModel.fromJson(Map<String, dynamic> json) {
    return WhiteboardSnapshotModel(
      id: json['id'] as int,
      lessonId: json['lesson_id'] as int,
      stepIndex: json['step_index'] as int? ?? 0,
      title: json['title'] as String? ?? 'Whiteboard Snapshot',
      studentStrokes: (json['student_strokes_json'] as List<dynamic>? ?? [])
          .map((s) => StudentStroke.fromJson(s as Map<String, dynamic>))
          .toList(),
      aiCommands: (json['ai_commands_json'] as List<dynamic>? ?? [])
          .map((c) => AIWhiteboardCommand.fromJson(c as Map<String, dynamic>))
          .toList(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}
