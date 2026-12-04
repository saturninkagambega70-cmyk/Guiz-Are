import 'package:dio/dio.dart';

import '../../../core/error/failure.dart';
import '../../auth/data/error_mapper.dart';
import '../domain/challenge.dart';
import '../presentation/challenges_bloc.dart';

class DioChallengeRepository implements ChallengeRepository {
  DioChallengeRepository({required this.dio});

  final Dio dio;

  @override
  Future<Result<List<Challenge>>> fetchByCourse(String courseId) async {
    try {
      final res = await dio.get<dynamic>('/challenges/by-course/$courseId');
      final body = res.data as Map<String, dynamic>;
      final items = (body['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Challenge.fromJson)
          .toList();
      return Success(items);
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<Challenge>> getById(String challengeId) async {
    try {
      final res = await dio.get<dynamic>('/challenges/$challengeId');
      final body = res.data as Map<String, dynamic>;
      return Success(Challenge.fromJson(body['challenge'] as Map<String, dynamic>));
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<RunResult>> runChallenge(
    String challengeId,
    List<ChallengeFile> files,
  ) async {
    try {
      final res = await dio.post<dynamic>(
        '/challenges/$challengeId/run',
        data: {
          'files': files
              .map((f) => {'name': f.name, 'content': f.content})
              .toList(),
        },
      );
      final body = res.data as Map<String, dynamic>;
      return Success(RunResult.fromJson(body['result'] as Map<String, dynamic>));
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<Challenge>> create({
    required String courseId,
    required String title,
    required String description,
    required String section,
    required String language,
    required List<Map<String, dynamic>> files,
    required List<Map<String, dynamic>> tests,
  }) async {
    try {
      final res = await dio.post<dynamic>(
        '/challenges',
        data: {
          'courseId': courseId,
          'title': title,
          'description': description,
          'section': section,
          'language': language,
          'status': 'published',
          'files': files,
          'tests': tests,
        },
      );
      final body = res.data as Map<String, dynamic>;
      return Success(Challenge.fromJson(body['challenge'] as Map<String, dynamic>));
    } catch (e) {
      return Err(mapDioError(e));
    }
  }
}
