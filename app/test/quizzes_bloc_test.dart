/// F11 — tests QuizzesBloc : prise de quiz, soumission, résultat.
///
/// Point R1 : la session reçue ne contient QUE des questions sans bonne
/// réponse — le test le vérifie explicitement (le client ne peut pas tricher).
library;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:quizarena/core/error/failure.dart';
import 'package:quizarena/features/quizzes/presentation/quizzes_bloc.dart';

class MockQuizRepository extends Mock implements QuizRepository {}

void main() {
  late MockQuizRepository repository;

  final session = TakeSession(
    attemptId: 'a1',
    quizId: 'q1',
    deadlineAt: DateTime.now().add(const Duration(minutes: 10)),
    questions: const [
      QuizQuestion(
        id: 'q1',
        order: 1,
        text: '2 + 2 = ?',
        choices: ['3', '4', '5'],
      ),
      QuizQuestion(
        id: 'q2',
        order: 2,
        text: '3 × 3 = ?',
        choices: ['6', '9', '12'],
      ),
    ],
  );

  const result = AttemptResult(
    attemptId: 'a1',
    score: 1,
    maxScore: 2,
    perQuestion: [
      QuestionResult(
        questionId: 'q1',
        selectedIndex: 1,
        correctIndex: 1,
        isCorrect: true,
      ),
      QuestionResult(
        questionId: 'q2',
        selectedIndex: 0,
        correctIndex: 1,
        isCorrect: false,
      ),
    ],
  );

  setUp(() {
    repository = MockQuizRepository();
  });

  blocTest<QuizzesBloc, QuizzesState>(
    'liste vide → QuizzesEmpty (F7)',
    build: () {
      when(() => repository.fetchQuizzes('c1'))
          .thenAnswer((_) async => const Success([]));
      return QuizzesBloc(repository: repository);
    },
    act: (bloc) => bloc.add(const QuizzesStarted('c1')),
    expect: () => [const QuizzesLoading(), const QuizzesEmpty()],
  );

  blocTest<QuizzesBloc, QuizzesState>(
    'R1 : la session de prise ne contient AUCUNE bonne réponse',
    build: () {
      when(() => repository.startAttempt('q1'))
          .thenAnswer((_) async => Success(session));
      return QuizzesBloc(repository: repository);
    },
    act: (bloc) => bloc.add(const QuizTakeRequested('q1')),
    expect: () => [const QuizzesLoading(), isA<QuizInProgress>()],
    verify: (bloc) {
      final state = bloc.state as QuizInProgress;
      // R1 : le type reçu par le client n'a AUCUN champ de correction — il
      // est structurellement impossible d'afficher la bonne réponse.
      for (final q in state.session.questions) {
        expect(q.props, isNot(contains('correctIndex')));
        expect(q.props, isNot(contains('isCorrect')));
        expect(q.choices, hasLength(3)); // que des propositions, sans étiquette
      }
      expect(state.session.questions, hasLength(2));
      // R2 : la deadline vient du serveur, pas d'un timer local.
      expect(state.session.deadlineAt.isAfter(DateTime.now()), isTrue);
    },
  );

  blocTest<QuizzesBloc, QuizzesState>(
    'réponse sélectionnée → answers mis à jour dans l\'état',
    build: () => QuizzesBloc(repository: repository),
    seed: () => QuizInProgress(session: session, answers: const {}),
    act: (bloc) => bloc
      ..add(const QuizAnswerChanged(questionId: 'q1', optionIndex: 1))
      ..add(const QuizAnswerChanged(questionId: 'q2', optionIndex: 0)),
    expect: () => [
      isA<QuizInProgress>().having((s) => s.answers, 'answers', {'q1': 1}),
      isA<QuizInProgress>().having((s) => s.answers, 'answers', {
        'q1': 1,
        'q2': 0,
      }),
    ],
  );

  blocTest<QuizzesBloc, QuizzesState>(
    'soumission : isSubmitting puis QuizFinished avec le score serveur',
    build: () {
      when(
        () => repository.submitAttempt(
          attemptId: 'a1',
          answers: {'q1': 1, 'q2': 0},
        ),
      ).thenAnswer((_) async => const Success(result));
      return QuizzesBloc(repository: repository);
    },
    seed: () =>
        QuizInProgress(session: session, answers: const {'q1': 1, 'q2': 0}),
    act: (bloc) => bloc.add(const QuizSubmitted()),
    expect: () => [
      isA<QuizInProgress>().having((s) => s.isSubmitting, 'isSubmitting', true),
      isA<QuizFinished>().having((s) => s.result.score, 'score', 1),
    ],
  );

  blocTest<QuizzesBloc, QuizzesState>(
    'soumission refusée (hors délai → 410) : on reste dans le quiz avec le failure',
    build: () {
      when(
        () => repository.submitAttempt(
          attemptId: 'a1',
          answers: any(named: 'answers'),
        ),
      ).thenAnswer(
        (_) async =>
            const Err(Failure(type: FailureType.gone, message: 'Time is up')),
      );
      return QuizzesBloc(repository: repository);
    },
    seed: () =>
        QuizInProgress(session: session, answers: const {'q1': 1, 'q2': 0}),
    act: (bloc) => bloc.add(const QuizSubmitted()),
    expect: () => [
      isA<QuizInProgress>().having((s) => s.isSubmitting, 'isSubmitting', true),
      isA<QuizInProgress>()
          .having((s) => s.isSubmitting, 'isSubmitting', false)
          .having((s) => s.submitFailure!.type, 'failure', FailureType.gone),
    ],
  );
}
