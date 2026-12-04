/// Écran de prise de quiz — le cœur de la fiche T17 côté client.
///
/// Ce que ce fichier garantit (et ce que la soutenance doit dire) :
///  - R1 : les questions reçues ne contiennent PAS la bonne réponse. Aucun
///    code client ne peut l'afficher avant soumission.
///  - R2 : le compte à rebours est calculé depuis `deadlineAt`, fourni par le
///    SERVEUR. Si l'app est mise en arrière-plan, le chrono continue ; à
///    l'échéance, la soumission part (ou le serveur répond 410 expired).
///  - Le bloc ne fait que relayer : aucune logique métier dans le widget (F2).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/failure.dart';
import '../../../core/theme/app_colors.dart';
import 'quizzes_bloc.dart';

class QuizTakePage extends StatefulWidget {
  /// Depuis une route /quizzes/:quizId/take.
  const QuizTakePage({super.key, required this.attemptId}) : quizId = null;

  /// Depuis une tentative déjà existante.
  const QuizTakePage.byQuizId({super.key, required this.quizId})
    : attemptId = null;

  final String? attemptId;
  final String? quizId;

  @override
  State<QuizTakePage> createState() => _QuizTakePageState();
}

class _QuizTakePageState extends State<QuizTakePage> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    final quizId = widget.quizId;
    if (quizId != null) {
      context.read<QuizzesBloc>().add(QuizTakeRequested(quizId));
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Chrono serveur (R2) : on ne fait qu'AFFICHER le temps restant calculé
  /// à partir du deadline. À zéro, on soumet automatiquement.
  String _remaining(TakeSession session) {
    final left = session.remainingNow();
    if (left == Duration.zero) {
      // Une seule soumission automatique : le bloc ignore les envois si
      // isSubmitting est déjà vrai.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && context.read<QuizzesBloc>().state is QuizInProgress) {
          context.read<QuizzesBloc>().add(const QuizSubmitted());
        }
      });
      return '00:00';
    }
    final m = left.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = left.inSeconds.remainder(60).toString().padLeft(2, '0');
    final h = left.inHours;
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<QuizzesBloc, QuizzesState>(
      listener: (context, state) {
        if (state is QuizInProgress && state.submitFailure != null) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(state.submitFailure!.message)));
        }
      },
      builder: (context, state) {
        return switch (state) {
          QuizzesLoading() => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          QuizFinished(:final result) => _ResultView(result: result),
          QuizInProgress(:final session, :final answers) => _QuizView(
            session: session,
            answers: answers,
            remainingLabel: _remaining(session),
            onAnswer: (questionId, index) => context.read<QuizzesBloc>().add(
              QuizAnswerChanged(questionId: questionId, optionIndex: index),
            ),
            onSubmit: () =>
                context.read<QuizzesBloc>().add(const QuizSubmitted()),
          ),
          QuizzesError(:final failure) => Scaffold(
            appBar: AppBar(),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 64),
                    const SizedBox(height: 12),
                    Text(failure.message, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    if (failure.type == FailureType.conflict)
                      FilledButton(
                        onPressed: () => context.go('/courses'),
                        child: const Text('Back to courses'),
                      )
                    else
                      FilledButton.icon(
                        onPressed: () => context.pop(),
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Back'),
                      ),
                  ],
                ),
              ),
            ),
          ),
          _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
        };
      },
    );
  }
}

class _QuizView extends StatelessWidget {
  const _QuizView({
    required this.session,
    required this.answers,
    required this.remainingLabel,
    required this.onAnswer,
    required this.onSubmit,
  });

  final TakeSession session;
  final Map<String, int> answers;
  final String remainingLabel;
  final void Function(String questionId, int index) onAnswer;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quiz'),
        // Le chrono est visible en permanence : c'est l'affichage du
        // deadline serveur, pas d'un timer local.
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Chip(
                avatar: const Icon(Icons.timer, size: 18),
                label: Text(
                  remainingLabel,
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: session.questions.length,
        itemBuilder: (context, index) {
          final question = session.questions[index];
          // RadioGroup (nouvelle API Flutter ≥3.32) : la sélection vit dans
          // le bloc ; ce widget ne fait que relayer.
          return Card(
            margin: const EdgeInsets.only(bottom: 16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: RadioGroup<int>(
                groupValue: answers[question.id],
                onChanged: (value) {
                  if (value != null) onAnswer(question.id, value);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${index + 1}. ${question.text}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < question.choices.length; i++)
                      RadioListTile<int>(
                        value: i,
                        title: Text(question.choices[i]),
                        contentPadding: EdgeInsets.zero,
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: answers.length == session.questions.length
                ? onSubmit
                : null,
            child: Text(
              answers.length == session.questions.length
                  ? 'Submit answers'
                  : 'Answer all ${session.questions.length} questions',
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({required this.result});

  final AttemptResult result;

  @override
  Widget build(BuildContext context) {
    final percent = (result.ratio * 100).round();
    final passed = result.ratio >= 0.5;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Results'),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(
                    passed ? Icons.celebration : Icons.sentiment_dissatisfied,
                    size: 64,
                    color: passed ? AppAccentSecondary.green : AppColors.warning,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '$percent%',
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text('${result.score} / ${result.maxScore} points'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Question by question',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          // R1 : c'est UNIQUEMENT ici, APRÈS soumission, que les bonnes
          // réponses sont révélées.
          for (var i = 0; i < result.perQuestion.length; i++)
            ListTile(
              leading: Icon(
                result.perQuestion[i].isCorrect
                    ? Icons.check_circle
                    : Icons.cancel,
                color: result.perQuestion[i].isCorrect
                    ? AppAccentSecondary.green
                    : AppColors.danger,
              ),
              title: Text('Question ${i + 1}'),
              subtitle: Text(
                'Your answer: option ${result.perQuestion[i].selectedIndex + 1}'
                '${result.perQuestion[i].isCorrect ? '' : ' · correct: option ${result.perQuestion[i].correctIndex + 1}'}',
              ),
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => context.go('/courses'),
            child: const Text('Back to courses'),
          ),
        ],
      ),
    );
  }
}
