import 'package:equatable/equatable.dart';

enum ChallengeLanguage { html, css, js, python }

ChallengeLanguage challengeLanguageFromString(String value) {
  return ChallengeLanguage.values.firstWhere(
    (e) => e.name == value,
    orElse: () => ChallengeLanguage.js,
  );
}

class ChallengeFile extends Equatable {
  const ChallengeFile({
    required this.name,
    required this.content,
    required this.editable,
  });

  final String name;
  final String content;
  final bool editable;

  factory ChallengeFile.fromJson(Map<String, dynamic> json) => ChallengeFile(
        name: json['name'] as String? ?? '',
        content: json['content'] as String? ?? '',
        editable: json['editable'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'content': content,
        'editable': editable,
      };

  ChallengeFile copyWith({String? content}) => ChallengeFile(
        name: name,
        content: content ?? this.content,
        editable: editable,
      );

  @override
  List<Object?> get props => [name, content, editable];
}

class ChallengeTestCase extends Equatable {
  const ChallengeTestCase({
    required this.id,
    required this.text,
    this.code,
  });

  final String id;
  final String text;
  final String? code; // null for students

  factory ChallengeTestCase.fromJson(Map<String, dynamic> json) => ChallengeTestCase(
        id: json['id'] as String? ?? '',
        text: json['text'] as String? ?? '',
        code: json['code'] as String?,
      );

  @override
  List<Object?> get props => [id, text, code];
}

class Challenge extends Equatable {
  const Challenge({
    required this.id,
    required this.courseId,
    required this.title,
    required this.description,
    required this.language,
    required this.files,
    required this.tests,
    required this.status,
    this.section = 'Part 1',
    this.order = 0,
    this.completed = false,
  });

  final String id;
  final String courseId;
  final String title;
  final String description;
  final String section;
  final ChallengeLanguage language;
  final List<ChallengeFile> files;
  final List<ChallengeTestCase> tests;
  final String status;
  final int order;
  final bool completed;

  factory Challenge.fromJson(Map<String, dynamic> json) => Challenge(
        id: json['id'] as String? ?? '',
        courseId: json['courseId'] as String? ?? '',
        title: json['title'] as String? ?? '',
        description: json['description'] as String? ?? '',
        section: json['section'] as String? ?? 'Part 1',
        order: (json['order'] as num?)?.toInt() ?? 0,
        language: challengeLanguageFromString(json['language'] as String? ?? 'js'),
        files: (json['files'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ChallengeFile.fromJson)
            .toList(),
        tests: (json['tests'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ChallengeTestCase.fromJson)
            .toList(),
        status: json['status'] as String? ?? 'draft',
        completed: json['completed'] as bool? ?? false,
      );

  Challenge copyWith({bool? completed, List<ChallengeFile>? files}) => Challenge(
        id: id,
        courseId: courseId,
        title: title,
        description: description,
        section: section,
        order: order,
        language: language,
        files: files ?? this.files,
        tests: tests,
        status: status,
        completed: completed ?? this.completed,
      );

  @override
  List<Object?> get props => [id, courseId, title, description, section, order, language, files, tests, status, completed];
}

class TestResult extends Equatable {
  const TestResult({
    required this.testId,
    required this.text,
    required this.passed,
    this.message = '',
  });

  final String testId;
  final String text;
  final bool passed;
  final String message;

  factory TestResult.fromJson(Map<String, dynamic> json) => TestResult(
        testId: json['testId'] as String? ?? '',
        text: json['text'] as String? ?? '',
        passed: json['passed'] as bool? ?? false,
        message: json['message'] as String? ?? '',
      );

  @override
  List<Object?> get props => [testId, text, passed, message];
}

class RunResult extends Equatable {
  const RunResult({
    required this.status,
    required this.results,
    required this.stdout,
    required this.stderr,
  });

  final String status;
  final List<TestResult> results;
  final String stdout;
  final String stderr;

  bool get allPassed => status == 'passed';

  factory RunResult.fromJson(Map<String, dynamic> json) => RunResult(
        status: json['status'] as String? ?? 'error',
        results: (json['results'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(TestResult.fromJson)
            .toList(),
        stdout: json['stdout'] as String? ?? '',
        stderr: json['stderr'] as String? ?? '',
      );

  @override
  List<Object?> get props => [status, results, stdout, stderr];
}
