/// Couche DATA — mapping des erreurs Dio vers Failure.
///
/// F3 : "failures mapped once at the data border". C'est le SEUL endroit du projet
/// qui traduit un DioException en Failure ; les blocs ne voient que des Result.
library;

import 'package:dio/dio.dart';

import '../../../core/error/failure.dart';

Failure mapDioError(Object error) {
  if (error is! DioException) {
    return Failure(type: FailureType.local, message: error.toString());
  }

  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
    case DioExceptionType.connectionError:
      // Hors ligne / coupure : F7 demande un écran d'erreur AVEC retry.
      return const Failure(
        type: FailureType.network,
        message: 'No connection. Check your network and try again.',
      );

    case DioExceptionType.cancel:
      return const Failure(
        type: FailureType.local,
        message: 'Request cancelled',
      );

    case DioExceptionType.badCertificate:
      return const Failure(
        type: FailureType.network,
        message: 'Insecure connection',
      );

    case DioExceptionType.badResponse:
      return mapErrorResponse(error.response);

    case DioExceptionType.unknown:
      return Failure(
        type: FailureType.local,
        message: error.message ?? 'Unexpected error',
      );
  }
}

/// Décode le format d'erreur unique de l'API (A5) :
///   { "error": { "code": "...", "message": "...", "details": [...] } }
Failure mapErrorResponse(Response<dynamic>? response) {
  final status = response?.statusCode;
  final data = response?.data;

  String message = 'Something went wrong';
  List<FieldError> fieldErrors = const [];
  String? code;

  if (data is Map<String, dynamic>) {
    final err = data['error'];
    if (err is Map<String, dynamic>) {
      message = err['message'] as String? ?? message;
      code = err['code'] as String?;
      final details = err['details'];
      if (details is List) {
        fieldErrors = details
            .whereType<Map<String, dynamic>>()
            .map(
              (d) => FieldError(
                field: (d['path'] ?? d['field'] ?? '') as String,
                message: (d['message'] ?? 'Invalid value') as String,
              ),
            )
            .toList();
      }
    }
  }

  final type = switch (code) {
    'UNAUTHORIZED' || 'TOKEN_EXPIRED' => FailureType.unauthorized,
    'FORBIDDEN' => FailureType.forbidden,
    'NOT_FOUND' => FailureType.notFound,
    'CONFLICT' => FailureType.conflict,
    'VALIDATION_ERROR' => FailureType.validation,
    'GONE' => FailureType.gone,
    'RATE_LIMITED' => FailureType.rateLimited,
    _ => _statusToType(status),
  };

  return Failure(
    type: type,
    message: message,
    fieldErrors: fieldErrors,
    statusCode: status,
  );
}

FailureType _statusToType(int? status) => switch (status) {
  400 || 422 => FailureType.validation,
  401 => FailureType.unauthorized,
  403 => FailureType.forbidden,
  404 => FailureType.notFound,
  409 => FailureType.conflict,
  410 => FailureType.gone,
  429 => FailureType.rateLimited,
  _ => FailureType.server,
};
