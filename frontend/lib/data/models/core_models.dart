class UserModel {
  final int id;
  final String email;
  final String fullName;
  final String preferredLevel;
  final bool isActive;

  UserModel({
    required this.id,
    required this.email,
    required this.fullName,
    required this.preferredLevel,
    required this.isActive,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] as int,
      email: json['email'] as String,
      fullName: json['full_name'] as String,
      preferredLevel: json['preferred_level'] as String? ?? 'Beginner',
      isActive: json['is_active'] as bool? ?? true,
    );
  }
}

class SubjectModel {
  final int id;
  final String slug;
  final String name;
  final String description;
  final String iconName;
  final int topicCount;

  SubjectModel({
    required this.id,
    required this.slug,
    required this.name,
    required this.description,
    required this.iconName,
    required this.topicCount,
  });

  factory SubjectModel.fromJson(Map<String, dynamic> json) {
    return SubjectModel(
      id: json['id'] as int,
      slug: json['slug'] as String,
      name: json['name'] as String,
      description: json['description'] as String? ?? '',
      iconName: json['icon_name'] as String? ?? 'school',
      topicCount: json['topic_count'] as int? ?? 0,
    );
  }
}

class TopicModel {
  final int id;
  final int subjectId;
  final String slug;
  final String name;
  final String description;
  final int estimatedMinutes;
  final List<String> defaultObjectives;

  TopicModel({
    required this.id,
    required this.subjectId,
    required this.slug,
    required this.name,
    required this.description,
    required this.estimatedMinutes,
    required this.defaultObjectives,
  });

  factory TopicModel.fromJson(Map<String, dynamic> json) {
    return TopicModel(
      id: json['id'] as int,
      subjectId: json['subject_id'] as int,
      slug: json['slug'] as String,
      name: json['name'] as String,
      description: json['description'] as String? ?? '',
      estimatedMinutes: json['estimated_minutes'] as int? ?? 20,
      defaultObjectives: (json['default_objectives_json'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}
