/// Couche DATA — implémentation CourseRepository (F3).
///
/// Mêmes règles que l'auth : TOUTE erreur est mappée UNE SEULE FOIS via
/// mapDioError, les blocs ne voient que des Result.
library;

import 'package:dio/dio.dart';

import '../../../core/error/failure.dart';
import '../../auth/data/error_mapper.dart';
import '../presentation/courses_bloc.dart';

class DioCourseRepository implements CourseRepository {
  DioCourseRepository({required this.dio});

  final Dio dio;

  @override
  Future<Result<List<Course>>> fetchMyCourses({
    int page = 1,
    String? search,
  }) async {
    try {
      final res = await dio.get<dynamic>(
        '/courses',
        queryParameters: {
          'page': page,
          'pageSize': 20,
          if (search != null && search.isNotEmpty) 'search': search,
        },
      );
      final body = res.data as Map<String, dynamic>;
      final items = (body['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Course.fromJson)
          .toList();
      return Success(items);
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<Course>> joinByCode(String code) async {
    try {
      final res = await dio.post<dynamic>(
        '/courses/join',
        data: {'code': code},
      );
      return Success(Course.fromJson(res.data as Map<String, dynamic>));
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<Course>> createCourse({
    required String name,
    required String? description,
  }) async {
    try {
      final data = <String, dynamic>{'name': name};
      if (description != null) data['description'] = description;
      final res = await dio.post<dynamic>('/courses', data: data);
      return Success(Course.fromJson(res.data as Map<String, dynamic>));
    } catch (e) {
      return Err(mapDioError(e));
    }
  }
}
