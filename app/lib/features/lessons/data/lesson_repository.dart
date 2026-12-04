import 'package:dio/dio.dart';
import '../../../core/error/failure.dart';
import '../../auth/data/error_mapper.dart';
import '../domain/lesson.dart';

abstract interface class LessonRepository {
  Future<Result<List<Lesson>>> fetchByCourse(String courseId);
  Future<Result<Lesson>> getById(String id);
  Future<Result<void>> complete(String id);
  Future<Result<Lesson>> create({required String courseId, required String title, required String content, required String section});
}

class DioLessonRepository implements LessonRepository {
  DioLessonRepository({required this.dio});
  final Dio dio;

  @override
  Future<Result<List<Lesson>>> fetchByCourse(String courseId) async {
    try {
      final res = await dio.get<dynamic>('/lessons/by-course/$courseId');
      final body = res.data as Map<String, dynamic>;
      final items = (body['items'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>().map(Lesson.fromJson).toList();
      return Success(items);
    } catch (e) { return Err(mapDioError(e)); }
  }

  @override
  Future<Result<Lesson>> getById(String id) async {
    try {
      final res = await dio.get<dynamic>('/lessons/$id');
      final body = res.data as Map<String, dynamic>;
      return Success(Lesson.fromJson(body['lesson'] as Map<String, dynamic>));
    } catch (e) { return Err(mapDioError(e)); }
  }

  @override
  Future<Result<void>> complete(String id) async {
    try {
      await dio.post<dynamic>('/lessons/$id/complete');
      return const Success(null);
    } catch (e) { return Err(mapDioError(e)); }
  }

  @override
  Future<Result<Lesson>> create({required String courseId, required String title, required String content, required String section}) async {
    try {
      final res = await dio.post<dynamic>('/lessons', data: {'courseId': courseId, 'title': title, 'content': content, 'section': section, 'status': 'published'});
      final body = res.data as Map<String, dynamic>;
      return Success(Lesson.fromJson(body['lesson'] as Map<String, dynamic>));
    } catch (e) { return Err(mapDioError(e)); }
  }
}
