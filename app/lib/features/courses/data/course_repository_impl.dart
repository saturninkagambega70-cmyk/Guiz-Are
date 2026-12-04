/// Couche DATA — implémentation CourseRepository (F3).
///
/// Mêmes règles que l'auth : TOUTE erreur est mappée UNE SEULE FOIS via
/// mapDioError, les blocs ne voient que des Result.
///
/// F9 : la dernière liste réussie est persistée en local (SharedPreferences,
/// données non sensibles — aucun token) pour démarrer hors ligne.
library;

import 'dart:convert';
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/error/failure.dart';
import '../../auth/data/error_mapper.dart';
import '../presentation/courses_bloc.dart';

class DioCourseRepository implements CourseRepository {
  DioCourseRepository({required this.dio, Future<SharedPreferences?>? prefs})
    : _prefsFuture = prefs ?? Future.value(null);

  final Dio dio;
  final Future<SharedPreferences?> _prefsFuture;

  Future<SharedPreferences?> get prefs => _prefsFuture;

  static const _cacheKey = 'qa_courses_cache';

  @override
  Future<List<Course>?> cachedCourses() async {
    final resolved = await prefs;
    if (resolved == null) return null;
    try {
      final raw = resolved.getString(_cacheKey);
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return null;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(Course.fromJson)
          .toList();
    } catch (_) {
      // Cache corrompu : on ignore (migrateur -> null -> passage par le réseau).
      return null;
    }
  }

  /// Écrit la dernière liste réussie dans le cache (F9).
  Future<void> _writeCache(List<Course> courses) async {
    final resolved = await prefs;
    if (resolved == null) return;
    try {
      await resolved.setString(
        _cacheKey,
        jsonEncode(courses.map((c) => c.toMap()).toList()),
      );
    } catch (_) {
      // Écriture en lecture seule (dans les tests) : jamais une erreur visible.
    }
  }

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
      await _writeCache(items);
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
      // Après join réussi, rafraîchit le cache en reflisant la liste.
      unawaited(_rebuildCache());
      return Success(Course.fromJson(res.data as Map<String, dynamic>));
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  /// Refait le cache depuis une requête réseau (utilisé après join).
  Future<void> _rebuildCache() async {
    if ((await prefs) == null) return;
    final result = await fetchMyCourses();
    result.fold(
      (_) {}, // en échec le cache reste inchangé — decode si !null pour faire typecheck
      (items) => _writeCache(items),
    );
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

  @override
  Future<Result<Course>> getById(String courseId) async {
    try {
      final res = await dio.get<dynamic>('/courses/$courseId');
      final body = res.data as Map<String, dynamic>;
      return Success(Course.fromJson(body['course'] as Map<String, dynamic>));
    } catch (e) {
      return Err(mapDioError(e));
    }
  }
}
