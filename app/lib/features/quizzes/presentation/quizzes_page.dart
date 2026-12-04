/// Liste des quizzes d'un cours — F7 (loading/empty/error/content).
library;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../certificates/presentation/certificate_card.dart';
import 'quizzes_bloc.dart';

class QuizzesPage extends StatefulWidget {
  const QuizzesPage({super.key, required this.courseId});

  final String courseId;

  @override
  State<QuizzesPage> createState() => _QuizzesPageState();
}

class _QuizzesPageState extends State<QuizzesPage> {
  @override
  void initState() {
    super.initState();
    context.read<QuizzesBloc>().add(QuizzesStarted(widget.courseId));
  }

  String _duration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return s == 0 ? '${m}min' : '${m}min ${s}s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quizzes')),
      body: BlocBuilder<QuizzesBloc, QuizzesState>(
        builder: (context, state) {
          return switch (state) {
            QuizzesLoading() => const Center(
              child: CircularProgressIndicator(),
            ),
            QuizzesError(:final failure) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 64),
                    const SizedBox(height: 12),
                    Text(failure.message, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => context.read<QuizzesBloc>().add(
                        QuizzesStarted(widget.courseId),
                      ),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
            QuizzesEmpty() => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                CertificateCard(courseId: widget.courseId),
                const SizedBox(height: 24),
                const Icon(Icons.quiz_outlined, size: 64),
                const SizedBox(height: 12),
                const Center(child: Text('No quizzes in this course yet')),
              ],
            ),
            QuizzesLoaded(:final quizzes) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: CertificateCard(courseId: widget.courseId),
                ),
                Expanded(
                  child: ListView.separated(
                    itemCount: quizzes.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final quiz = quizzes[index];
                      final statusIcon = switch (quiz.status) {
                        'published' => const Icon(Icons.play_circle_outline),
                        'closed' => const Icon(Icons.lock_outline),
                        _ => const Icon(Icons.edit_outlined),
                      };
                      return ListTile(
                        leading: statusIcon,
                        title: Text(quiz.title),
                        subtitle: Text(
                          '${quiz.questionCount} question(s) · '
                          '${_duration(quiz.durationSeconds)}'
                          '${quiz.attemptCount > 0 ? ' · already taken' : ''}',
                        ),
                        trailing: quiz.canTake
                            ? const FilledButton.tonal(
                                onPressed: null,
                                child: Text('Start'),
                              )
                            : null,
                        // Une tentative par étudiant (R3) : si déjà prise, inutile
                        // d'appeler le serveur, il répondrait 409.
                        onTap: quiz.canTake && quiz.attemptCount == 0
                            ? () => context.go('/quizzes/${quiz.id}/take')
                            : null,
                      );
                    },
                  ),
                ),
              ],
            ),
            _ => const SizedBox.shrink(),
          };
        },
      ),
    );
  }
}
