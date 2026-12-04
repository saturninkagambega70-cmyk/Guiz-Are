/// Couche DATA — implémentation QuizRepository (F3).
///
/// Point crucial pour la fiche T17 :
///  - startAttempt renvoie les questions SANS correctIndex (le serveur les
///    exclut déjà — R1 — et le client n'a aucun code pour les demander) ;
///  - le compte à rebours affiché vient de `deadlineAt`, calculé par le
///    serveur (R2) : le client ne fait qu'afficher, jamais décider.
library;

import 'package:dio/dio.dart';

import '../../../core/error/failure.dart';
import '../../auth/data/error_mapper.dart';
import '../presentation/quizzes_bloc.dart';

class DioQuizRepository implements QuizRepository {
  DioQuizRepository({required this.dio});

  final Dio dio;

  @override
  Future<Result<LeaderboardSummary>> fetchLeaderboard(String quizId) async {
    try {
      final res = await dio.get<dynamic>('/quizzes/$quizId/leaderboard');
      final body = res.data as Map<String, dynamic>;
      return Success(
        LeaderboardSummary(
          quizTitle: body['title'] as String? ?? '',
          entries: (body['entries'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(LeaderboardEntry.fromJson)
              .toList(),
        ),
      );
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<List<QuizSummary>>> fetchQuizzes(String courseId) async {
    try {
      final res = await dio.get<dynamic>(
        '/courses/$courseId/quizzes',
        queryParameters: {'page': 1, 'pageSize': 50},
      );
      final body = res.data as Map<String, dynamic>;
      final items = (body['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QuizSummary.fromJson)
          .toList();
      return Success(items);
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<TakeSession>> startAttempt(String quizId) async {
    try {
      final res = await dio.post<dynamic>('/quizzes/$quizId/attempts');
      final body = res.data as Map<String, dynamic>;
      // Enveloppe réelle : { attempt: { id, deadlineAt, ... }, quiz, questions }
      final attempt = body['attempt'] as Map<String, dynamic>;
      return Success(
        TakeSession(
          attemptId: attempt['id'] as String,
          quizId: attempt['quizId'] as String? ?? quizId,
          deadlineAt: DateTime.parse(attempt['deadlineAt'] as String),
          startedAt: attempt['startedAt'] == null
              ? null
              : DateTime.parse(attempt['startedAt'] as String),
          questions: (body['questions'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(QuizQuestion.fromJson)
              .toList(),
        ),
      );
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<QuizSummary>> createQuiz({
    required String courseId,
    required String title,
    required String section,
    required int timeLimitSeconds,
  }) async {
    try {
      final res = await dio.post<dynamic>('/quizzes', data: {
        'courseId': courseId,
        'title': title,
        'section': section,
        'timeLimitSeconds': timeLimitSeconds,
      });
      final body = res.data as Map<String, dynamic>;
      return Success(QuizSummary.fromJson(body['quiz'] as Map<String, dynamic>));
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<AttemptResult>> submitAttempt({
    required String attemptId,
    required Map<String, int> answers,
  }) async {
    try {
      final res = await dio.post<dynamic>(
        '/attempts/$attemptId/submit',
        data: {
          'answers': [
            for (final entry in answers.entries)
              {'questionId': entry.key, 'selectedIndex': entry.value},
          ],
        },
      );
      // Enveloppe réelle : { result: { id, score, maxScore, perQuestion } }
      final body = res.data as Map<String, dynamic>;
      final result = body['result'] as Map<String, dynamic>;
      return Success(
        AttemptResult.fromJson({...result, 'attemptId': result['id']}),
      );
    } catch (e) {
      return Err(mapDioError(e));
    }
  }
}
