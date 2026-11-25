/// Page Live (AD1) — affichage en temps réel d'un quiz en direct.
library;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'live_quiz_bloc.dart';
import 'quizzes_bloc.dart';

class LiveQuizPage extends StatefulWidget {
  const LiveQuizPage({super.key, required this.quizId});

  final String quizId;

  @override
  State<LiveQuizPage> createState() => _LiveQuizPageState();
}

class _LiveQuizPageState extends State<LiveQuizPage> {
  @override
  void initState() {
    super.initState();
    context.read<LiveQuizBloc>().add(LiveQuizStartedEvent(widget.quizId));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Live Quiz')),
      body: BlocBuilder<LiveQuizBloc, LiveQuizState>(
        builder: (context, state) => switch (state) {
          LiveQuizLoading() => const Center(child: CircularProgressIndicator()),
          LiveQuizEnded() => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.stop_circle_outlined, size: 48),
                const SizedBox(height: 8),
                const Text('The live quiz has ended.'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.go('/courses'),
                  child: const Text('Back to courses'),
                ),
              ],
            ),
          ),
          LiveQuizConnected(:final deadlineAt, :final questions) =>
            _LiveQuestions(
              deadlineAt: deadlineAt,
              questions: questions,
              onSendAnswer: (qId, idx) =>
                  context.read<LiveQuizBloc>().sendAnswer(qId, idx),
            ),
          _ => const SizedBox.shrink(),
        },
      ),
    );
  }
}

class _LiveQuestions extends StatelessWidget {
  const _LiveQuestions({
    required this.deadlineAt,
    required this.questions,
    required this.onSendAnswer,
  });

  final DateTime deadlineAt;
  final List<QuizQuestion> questions;
  final Future<void> Function(String, int) onSendAnswer;

  String _format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // R2 (AD1) : le chrono affiché est celui du DEADLINE SERVEUR (ici
        // diffusé en live par le teacher via WS) — client affiche seulement.
        Chip(
          avatar: const Icon(Icons.timer),
          label: Text(_format(deadlineAt.difference(DateTime.now()))),
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < questions.length; i++)
          Card(
            child: ListTile(
              leading: CircleAvatar(child: Text('${i + 1}')),
              title: Text(questions[i].text),
              subtitle: questions[i].choices.isEmpty
                  ? null
                  : Text(questions[i].choices.join(', ')),
            ),
          ),
        // F8 AD1: les réponses des étudiants sont diffusées vivants : affichées
        // comme une "activité" — l'UI ne montre rien ici pour rester simple,
        // mais le bloc reçoit LiveQuizSubmission (extension future).
      ],
    );
  }
}
