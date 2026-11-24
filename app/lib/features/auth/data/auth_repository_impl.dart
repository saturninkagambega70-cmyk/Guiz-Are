/// Couche DATA — implémentation du contrat AuthRepository (F3).
///
/// Responsabilités :
///  - appeler l'API (Dio) ;
///  - maper TOUTE erreur en Failure via mapDioError (unique point de mapping) ;
///  - persister l'access token en storage sécurisé (F6) ;
///  - exposer /auth/refresh à l'intercepteur (F6).
library;

import 'package:dio/dio.dart';

import '../../../core/error/failure.dart';
import '../../../core/network/token_storage.dart';
import '../domain/auth_repository.dart';
import '../domain/user.dart';
import 'error_mapper.dart';

class DioAuthRepository implements AuthRepository {
  DioAuthRepository({required this.dio, required this.tokenStorage});

  final Dio dio;
  final TokenStorage tokenStorage;

  static const _refreshPath = '/auth/refresh';

  @override
  Future<Result<AuthSession>> login(Credentials credentials) async {
    try {
      final res = await dio.post<dynamic>(
        '/auth/login',
        data: {'email': credentials.email, 'password': credentials.password},
      );
      return await _toSession(res.data as Map<String, dynamic>);
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<AuthSession>> register(RegisterInput input) async {
    try {
      final res = await dio.post<dynamic>(
        '/auth/register',
        data: {
          'email': input.email,
          'password': input.password,
          'displayName': input.displayName,
          'role': input.role.name,
        },
      );
      return await _toSession(res.data as Map<String, dynamic>);
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<void>> refresh() async {
    try {
      final res = await dio.post<dynamic>(_refreshPath);
      final body = res.data;
      if (body is Map<String, dynamic> && body['accessToken'] is String) {
        await tokenStorage.writeAccessToken(body['accessToken'] as String);
      }
      return const Success(null);
    } catch (e) {
      // Le refresh a échoué : on purge le token local pour ne pas boucler à l'infini.
      await tokenStorage.clear();
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<User>> restoreSession() async {
    final token = await tokenStorage.readAccessToken();
    if (token == null || token.isEmpty) {
      return const Err(
        Failure(type: FailureType.unauthorized, message: 'No session'),
      );
    }
    try {
      final res = await dio.get<dynamic>('/auth/me');
      final body = res.data as Map<String, dynamic>;
      return Success(User.fromJson(body['user'] as Map<String, dynamic>));
    } catch (e) {
      final failure = mapDioError(e);
      // 401 sur /me : on tente UN refresh puis on rejoue une fois (l'intercepteur
      // le fait aussi, mais restoreSession doit rester correct si l'intercepteur
      // est court-circuité, par exemple au boot).
      if (failure.type == FailureType.unauthorized) {
        final refreshed = await refresh();
        if (refreshed.isSuccess) {
          try {
            final res = await dio.get<dynamic>('/auth/me');
            final body = res.data as Map<String, dynamic>;
            return Success(User.fromJson(body['user'] as Map<String, dynamic>));
          } catch (retryError) {
            return Err(mapDioError(retryError));
          }
        }
      }
      return Err(failure);
    }
  }

  @override
  Future<Result<void>> logout() async {
    try {
      await dio.post<dynamic>('/auth/logout');
    } catch (_) {
      // Le logout doit TOUJOURS purger le local, même si le serveur est injoignable :
      // c'est une décision de sécurité, pas une erreur à afficher.
    }
    await tokenStorage.clear();
    return const Success(null);
  }

  @override
  Future<bool> hasToken() async {
    final token = await tokenStorage.readAccessToken();
    return token != null && token.isNotEmpty;
  }

  Future<Result<AuthSession>> _toSession(Map<String, dynamic> body) async {
    final token = body['accessToken'] as String?;
    if (token == null) {
      return const Err(
        Failure(type: FailureType.server, message: 'Malformed response'),
      );
    }
    // Le token est ATTENDU avant de renvoyer le succès : sinon la requête qui suit
    // immédiatement le login partirait sans token et échouerait en 401.
    await tokenStorage.writeAccessToken(token);
    return Success(
      AuthSession(
        user: User.fromJson(body['user'] as Map<String, dynamic>),
        accessToken: token,
      ),
    );
  }
}
