import 'package:equatable/equatable.dart';

class Lesson extends Equatable {
  const Lesson({
    required this.id,
    required this.courseId,
    required this.title,
    required this.content,
    required this.section,
    required this.status,
    this.order = 0,
    this.completed = false,
  });

  final String id;
  final String courseId;
  final String title;
  final String content;
  final String section;
  final String status;
  final int order;
  final bool completed;

  factory Lesson.fromJson(Map<String, dynamic> json) => Lesson(
        id: json['id'] as String? ?? '',
        courseId: json['courseId'] as String? ?? '',
        title: json['title'] as String? ?? '',
        content: json['content'] as String? ?? '',
        section: json['section'] as String? ?? 'Part 1',
        status: json['status'] as String? ?? 'draft',
        order: (json['order'] as num?)?.toInt() ?? 0,
        completed: json['completed'] as bool? ?? false,
      );

  @override
  List<Object?> get props => [id, courseId, title, content, section, status, order, completed];
}
