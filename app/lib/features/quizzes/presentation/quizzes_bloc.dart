/// Feature quizzes — liste des quizzes d'un cours, puis prise d'un quiz.
///
/// F7 : états loading / empty / error / content distincts.
/// F8 : pas de transformer ici (pas de saisie), mais les transitions sont
/// strictement séquentielles.
library;

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failure.dart';

// ------------------------------------------------------------------ Entités

class QuizSummary extends Equatable {
  const QuizSummary({
    required this.id,
    required this.title,
    required this.status,
    required this.questionCount,
    required this.durationSeconds,
    required this.attemptCount,
    this.section = 'Part 1',
    this.order = 0,
  });

  final String id;
  final String title;
  final String section;

  /// draft | published | closed
  final String status;
  final int questionCount;
  final int durationSeconds;
  final int attemptCount;
  final int order;

  bool get canTake => status == 'published';

  factory QuizSummary.fromJson(Map<String, dynamic> json) => QuizSummary(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    section: json['section'] as String? ?? 'Part 1',
    status: json['status'] as String? ?? 'draft',
    questionCount: (json['questionCount'] as num?)?.toInt() ?? 0,
    durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
    attemptCount: (json['attemptCount'] as num?)?.toInt() ?? 0,
    order: (json['order'] as num?)?.toInt() ?? 0,
  );

  @override
  List<Object?> get props => [
    id,
    title,
    section,
    status,
    questionCount,
    durationSeconds,
    order,
    attemptCount,
  ];
}

/// Question SANS correctIndex (R1) : le serveur ne l'envoie jamais avant
/// soumission. Le client ne peut donc pas tricher, même en décompilant l'APK.
class QuizQuestion extends Equatable {
  const QuizQuestion({
    required this.id,
    required this.order,
    required this.text,
    required this.choices,
  });

  final String id;
  final int order;
  final String text;
  final List<String> choices;

  factory QuizQuestion.fromJson(Map<String, dynamic> json) => QuizQuestion(
    id: json['id'] as String,
    order: (json['order'] as num?)?.toInt() ?? 0,
    text: json['text'] as String? ?? '',
    choices: (json['choices'] as List<dynamic>? ?? const []).cast<String>(),
  );

  @override
  List<Object?> get props => [id, order, text, choices];
}

// ------------------------------------------------------------------ Repository

abstract interface class QuizRepository {
  Future<Result<List<QuizSummary>>> fetchQuizzes(String courseId);

  /// Démarre (ou reprend) une tentative : renvoie l'attempt + les questions
  /// SANS bonne réponse (R1) + le deadline serveur (R2).
  Future<Result<TakeSession>> startAttempt(String quizId);

  /// C6 — classement d'un quiz (étudiants + teacher propriétaire via A7).
  Future<Result<LeaderboardSummary>> fetchLeaderboard(String quizId);

  Future<Result<AttemptResult>> submitAttempt({
    required String attemptId,
    required Map<String, int> answers,
  });

  Future<Result<QuizSummary>> createQuiz({
    required String courseId,
    required String title,
    required String section,
    required int timeLimitSeconds,
  });
}

class TakeSession extends Equatable {
  const TakeSession({
    required this.attemptId,
    required this.quizId,
    required this.deadlineAt,
    required this.questions,
    this.startedAt,
  });

  final String attemptId;
  final String quizId;

  /// Deadline imposée par le SERVEUR (R2) — le client ne fait qu'afficher.
  final DateTime deadlineAt;
  final DateTime? startedAt;
  final List<QuizQuestion> questions;

  Duration remainingNow() {
    final left = deadlineAt.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  @override
  List<Object?> get props => [
    attemptId,
    quizId,
    deadlineAt,
    startedAt,
    questions,
  ];
}

class QuestionResult extends Equatable {
  const QuestionResult({
    required this.questionId,
    required this.selectedIndex,
    required this.correctIndex,
    required this.isCorrect,
  });

  final String questionId;
  final int selectedIndex;
  final int correctIndex;
  final bool isCorrect;

  factory QuestionResult.fromJson(Map<String, dynamic> json) => QuestionResult(
    questionId: json['questionId'] as String,
    selectedIndex: (json['selectedIndex'] as num?)?.toInt() ?? -1,
    correctIndex: (json['correctIndex'] as num?)?.toInt() ?? -1,
    isCorrect: json['isCorrect'] as bool? ?? false,
  );

  @override
  List<Object?> get props => [
    questionId,
    selectedIndex,
    correctIndex,
    isCorrect,
  ];
}

class AttemptResult extends Equatable {
  const AttemptResult({
    required this.attemptId,
    required this.score,
    required this.maxScore,
    required this.perQuestion,
  });

  final String attemptId;
  final int score;
  final int maxScore;
  final List<QuestionResult> perQuestion;

  double get ratio => maxScore == 0 ? 0 : score / maxScore;

  factory AttemptResult.fromJson(Map<String, dynamic> json) => AttemptResult(
    attemptId: json['attemptId'] as String,
    score: (json['score'] as num?)?.toInt() ?? 0,
    maxScore: (json['maxScore'] as num?)?.toInt() ?? 0,
    perQuestion: (json['perQuestion'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(QuestionResult.fromJson)
        .toList(),
  );

  @override
  List<Object?> get props => [attemptId, score, maxScore, perQuestion];
}

// ------------------------------------------------------------------ Leaderboard (C6)

class LeaderboardEntry extends Equatable {
  const LeaderboardEntry({
    required this.rank,
    required this.studentId,
    required this.score,
    required this.maxScore,
    required this.attempts,
    this.displayName,
  });

  final int rank;
  final String studentId;
  final int score;
  final int maxScore;
  final int attempts;

  /// Complété en local via GET /courses/:id/students (noms affichés).
  final String? displayName;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) =>
      LeaderboardEntry(
        rank: (json['rank'] as num?)?.toInt() ?? 0,
        studentId: json['studentId'] as String,
        score: (json['score'] as num?)?.toInt() ?? 0,
        maxScore: (json['maxScore'] as num?)?.toInt() ?? 0,
        attempts: (json['attempts'] as num?)?.toInt() ?? 0,
        displayName: json['displayName'] as String?,
      );

  @override
  List<Object?> get props => [
    rank,
    studentId,
    score,
    maxScore,
    attempts,
    displayName,
  ];
}

class LeaderboardSummary extends Equatable {
  const LeaderboardSummary({required this.quizTitle, required this.entries});
  final String quizTitle;
  final List<LeaderboardEntry> entries;
  @override
  List<Object?> get props => [quizTitle, entries];
}

// ------------------------------------------------------------------ Events

sealed class QuizzesEvent extends Equatable {
  const QuizzesEvent();
  @override
  List<Object?> get props => [];
}

class QuizLeaderboardRequested extends QuizzesEvent {
  const QuizLeaderboardRequested(this.quizId);
  final String quizId;
  @override
  List<Object?> get props => [quizId];
}

class QuizzesStarted extends QuizzesEvent {
  const QuizzesStarted(this.courseId);
  final String courseId;
  @override
  List<Object?> get props => [courseId];
}

class QuizTakeRequested extends QuizzesEvent {
  const QuizTakeRequested(this.quizId);
  final String quizId;
  @override
  List<Object?> get props => [quizId];
}

class QuizAnswerChanged extends QuizzesEvent {
  const QuizAnswerChanged({
    required this.questionId,
    required this.optionIndex,
  });
  final String questionId;
  final int optionIndex;
  @override
  List<Object?> get props => [questionId, optionIndex];
}

class QuizSubmitted extends QuizzesEvent {
  const QuizSubmitted();
}

// ------------------------------------------------------------------ States

sealed class QuizzesState extends Equatable {
  const QuizzesState();
  @override
  List<Object?> get props => [];
}

class QuizzesLoading extends QuizzesState {
  const QuizzesLoading();
}

class QuizzesEmpty extends QuizzesState {
  const QuizzesEmpty();
}

class QuizzesError extends QuizzesState {
  const QuizzesError(this.failure);
  final Failure failure;
  @override
  List<Object?> get props => [failure];
}

class QuizzesLoaded extends QuizzesState {
  const QuizzesLoaded({required this.quizzes});
  final List<QuizSummary> quizzes;
  @override
  List<Object?> get props => [quizzes];
}

/// Session de prise en cours (questions + chrono serveur + réponses saisies).
class QuizInProgress extends QuizzesState {
  const QuizInProgress({
    required this.session,
    required this.answers,
    this.isSubmitting = false,
    this.submitFailure,
  });

  final TakeSession session;
  final Map<String, int> answers;
  final bool isSubmitting;
  final Failure? submitFailure;

  QuizInProgress copyWith({
    Map<String, int>? answers,
    bool? isSubmitting,
    Failure? submitFailure,
  }) => QuizInProgress(
    session: session,
    answers: answers ?? this.answers,
    isSubmitting: isSubmitting ?? this.isSubmitting,
    submitFailure: submitFailure,
  );

  @override
  List<Object?> get props => [session, answers, isSubmitting, submitFailure];
}

/// Résultat affiché après soumission : score + détail par question (R1 respectée :
/// les bonnes réponses ne sont révélées qu'ICI, après soumission).
class QuizFinished extends QuizzesState {
  const QuizFinished({required this.result});
  final AttemptResult result;
  @override
  List<Object?> get props => [result];
}

// ------------------------------------------------------------------ Bloc

class LeaderboardLoading extends QuizzesState {
  const LeaderboardLoading();
}

class LeaderboardLoaded extends QuizzesState {
  const LeaderboardLoaded({required this.summary});
  final LeaderboardSummary summary;
  @override
  List<Object?> get props => [summary];
}

class LeaderboardEmpty extends QuizzesState {
  const LeaderboardEmpty();
}

class LeaderboardError extends QuizzesState {
  const LeaderboardError(this.failure);
  final Failure failure;
  @override
  List<Object?> get props => [failure];
}

class QuizzesBloc extends Bloc<QuizzesEvent, QuizzesState> {
  QuizzesBloc({required this.repository}) : super(const QuizzesLoading()) {
    on<QuizzesStarted>(_onStarted);
    on<QuizTakeRequested>(_onTake);
    on<QuizAnswerChanged>(_onAnswer);
    on<QuizSubmitted>(_onSubmit);
    on<QuizLeaderboardRequested>(_onLeaderboard);
  }

  final QuizRepository repository;

  Future<void> _onStarted(
    QuizzesStarted event,
    Emitter<QuizzesState> emit,
  ) async {
    emit(const QuizzesLoading());
    final result = await repository.fetchQuizzes(event.courseId);
    result.fold(
      (failure) => emit(QuizzesError(failure)),
      (quizzes) => quizzes.isEmpty
          ? emit(const QuizzesEmpty())
          : emit(QuizzesLoaded(quizzes: quizzes)),
    );
  }

  Future<void> _onTake(
    QuizTakeRequested event,
    Emitter<QuizzesState> emit,
  ) async {
    emit(const QuizzesLoading());
    final result = await repository.startAttempt(event.quizId);
    result.fold(
      (failure) => emit(QuizzesError(failure)),
      (session) => emit(QuizInProgress(session: session, answers: const {})),
    );
  }

  void _onAnswer(QuizAnswerChanged event, Emitter<QuizzesState> emit) {
    final current = state;
    if (current is! QuizInProgress) return;
    final updated = Map<String, int>.from(current.answers)
      ..[event.questionId] = event.optionIndex;
    emit(current.copyWith(answers: updated, submitFailure: null));
  }

  Future<void> _onLeaderboard(
    QuizLeaderboardRequested event,
    Emitter<QuizzesState> emit,
  ) async {
    emit(const LeaderboardLoading());
    final result = await repository.fetchLeaderboard(event.quizId);
    result.fold(
      (failure) => emit(LeaderboardError(failure)),
      (summary) => emit(
        summary.entries.isEmpty
            ? const LeaderboardEmpty()
            : LeaderboardLoaded(summary: summary),
      ),
    );
  }

  Future<void> _onSubmit(
    QuizSubmitted event,
    Emitter<QuizzesState> emit,
  ) async {
    final current = state;
    if (current is! QuizInProgress || current.isSubmitting) return;

    emit(current.copyWith(isSubmitting: true, submitFailure: null));
    final result = await repository.submitAttempt(
      attemptId: current.session.attemptId,
      answers: current.answers,
    );
    result.fold(
      (failure) =>
          emit(current.copyWith(isSubmitting: false, submitFailure: failure)),
      (attemptResult) => emit(QuizFinished(result: attemptResult)),
    );
  }
}
