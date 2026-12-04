import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../../challenges/domain/challenge.dart';
import '../../challenges/presentation/challenges_bloc.dart';
import '../../quizzes/presentation/quizzes_bloc.dart';
import '../presentation/courses_bloc.dart';
import '../../lessons/data/lesson_repository.dart';
import '../../lessons/domain/lesson.dart';

class CourseCurriculumPage extends StatefulWidget {
  const CourseCurriculumPage({super.key, required this.courseId});

  final String courseId;

  @override
  State<CourseCurriculumPage> createState() => _CourseCurriculumPageState();
}

class _CourseCurriculumPageState extends State<CourseCurriculumPage> {
  late Future<_CurriculumData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_CurriculumData> _load() async {
    final courseRepo = getIt<CourseRepository>();
    final quizRepo = getIt<QuizRepository>();
    final challengeRepo = getIt<ChallengeRepository>();
    final lessonRepo = getIt<LessonRepository>();

    final results = await Future.wait([
      courseRepo.getById(widget.courseId),
      quizRepo.fetchQuizzes(widget.courseId),
      challengeRepo.fetchByCourse(widget.courseId),
      lessonRepo.fetchByCourse(widget.courseId),
    ]);

    final courseResult = results[0] as dynamic;
    final quizResult = results[1] as dynamic;
    final challengeResult = results[2] as dynamic;
    final lessonResult = results[3] as dynamic;

    String title = 'Course';
    courseResult.fold((_) {}, (c) => title = c.name);

    List<QuizSummary> quizzes = const [];
    quizResult.fold((_) {}, (items) => quizzes = List<QuizSummary>.from(items));

    List<Challenge> challenges = const [];
    challengeResult.fold((_) {}, (items) => challenges = List<Challenge>.from(items));

    List<Lesson> lessons = const [];
    lessonResult.fold((_) {}, (items) => lessons = List<Lesson>.from(items));

    final sections = <String, List<_Step>>{};
    for (final l in lessons) {
      sections.putIfAbsent(l.section, () => []).add(_Step.lesson(l));
    }
    for (final q in quizzes) {
      sections.putIfAbsent(q.section, () => []).add(_Step.quiz(q));
    }
    for (final c in challenges) {
      sections.putIfAbsent(c.section, () => []).add(_Step.challenge(c));
    }
    for (final entry in sections.values) {
      entry.sort((a, b) => a.order.compareTo(b.order));
    }

    return _CurriculumData(title: title, sections: sections);
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final isAuth = authState is AuthStateAuthenticated;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Curriculum'),
        actions: [
          if (!isAuth)
            TextButton(
              onPressed: () => context.go('/login'),
              child: const Text('Sign in', style: TextStyle(color: Colors.white)),
            ),
        ],
      ),
      body: FutureBuilder<_CurriculumData>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          if (data == null) {
            return Center(child: Text('Unable to load curriculum. ${snapshot.error ?? ''}'));
          }
          final allSteps = data.sections.values.expand((s) => s).toList();
          final doneCount = allSteps.where((s) => s.completed).length;
          final pct = allSteps.isEmpty ? 0 : (doneCount * 100 / allSteps.length).round();
          final nextStep = allSteps.where((s) => !s.completed).cast<_Step?>().firstWhere((_) => true, orElse: () => null);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(data.title, style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text('$doneCount / ${allSteps.length} completed ($pct%)', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: allSteps.isEmpty ? 0 : doneCount / allSteps.length),
              const SizedBox(height: 16),
              if (nextStep != null && isAuth)
                FilledButton.icon(
                  onPressed: () => _openStep(context, nextStep),
                  icon: const Icon(Icons.play_arrow),
                  label: Text('Continue: ${nextStep.title}'),
                ),

              if (!isAuth)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Sign in to track your progress and run challenges.'),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: () => context.go('/login'), child: const Text('Sign in')),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Text('Choose a part, then complete each step in order.', style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 16),
              if (data.sections.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No curriculum items yet. Sign in as a teacher to add quizzes and challenges.'),
                  ),
                ),
              for (final entry in data.sections.entries)
                _SectionCard(
                  courseId: widget.courseId,
                  section: entry.key,
                  steps: entry.value,
                  isAuth: isAuth,
                  onRefresh: () => setState(() => _future = _load()),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openStep(BuildContext context, _Step step) async {
    if (step.isLesson) {
      await context.push('/courses/${widget.courseId}/lessons/${step.lesson!.id}');
    } else if (step.isChallenge) {
      await context.push('/courses/${widget.courseId}/challenges/${step.challenge!.id}');
    } else {
      await context.push('/quizzes/${step.quiz!.id}/take');
    }
    if (mounted) setState(() => _future = _load());
  }

}

class _CurriculumData {
  _CurriculumData({required this.title, required this.sections});
  final String title;
  final Map<String, List<_Step>> sections;
}

class _Step {
  _Step.quiz(this.quiz) : challenge = null, lesson = null;
  _Step.challenge(this.challenge) : quiz = null, lesson = null;
  _Step.lesson(this.lesson) : quiz = null, challenge = null;
  final QuizSummary? quiz;
  final Challenge? challenge;
  final Lesson? lesson;

  bool get isChallenge => challenge != null;
  bool get isLesson => lesson != null;
  int get order => isLesson ? lesson!.order : isChallenge ? challenge!.order : quiz!.order;
  String get title => isLesson ? lesson!.title : isChallenge ? challenge!.title : quiz!.title;
  bool get completed => isLesson ? lesson!.completed : isChallenge ? challenge!.completed : (quiz!.attemptCount > 0);
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.courseId,
    required this.section,
    required this.steps,
    required this.isAuth,
    required this.onRefresh,
  });

  final String courseId;
  final String section;
  final List<_Step> steps;
  final bool isAuth;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final done = steps.where((s) => s.completed).length;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded: true,
        title: Text(section, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text('$done / ${steps.length} completed'),
        children: [
          for (final step in steps)
            ListTile(
              leading: Icon(step.completed ? Icons.check_circle : (step.isLesson ? Icons.menu_book_outlined : step.isChallenge ? Icons.code : Icons.quiz_outlined)),
              title: Text(step.title),
              subtitle: Text(step.isLesson ? 'Lesson' : step.isChallenge ? 'Coding challenge' : 'Quiz'),
              trailing: const Icon(Icons.chevron_right),
              onTap: !isAuth
                  ? () => context.go('/login')
                  : () async {
                      if (step.isLesson) {
                        await context.push('/courses/$courseId/lessons/${step.lesson!.id}');
                      } else if (step.isChallenge) {
                        await context.push('/courses/$courseId/challenges/${step.challenge!.id}');
                      } else {
                        await context.push('/quizzes/${step.quiz!.id}/take');
                      }
                      onRefresh();
                    },
            ),
        ],
      ),
    );
  }
}
