/// F6 + F3 — Client Dio : injecte l'access token, et surtout fait le REFRESH AUTOMATIQUE
/// DE MANIÈRE CONCURRENCE-SAFE.
///
/// C'est LA question classique de la soutenance :
///   « Que se passe-t-il si trois requêtes échouent en 401 en même temps ? »
///
/// Réponse (implémentée ci-dessous) : le premier 401 déclenche un seul appel de refresh,
/// tous les autres attendent LE MÊME Future (`_refreshing`) au lieu d'en lancer un deuxième.
/// Une fois le token renouvelé, chacun rejoue sa requête d'origine avec le nouveau token.
/// Si le refresh échoue, tout le monde échoue et l'événement [onSessionExpired] est émis
/// (le routeur ramène à l'écran de connexion).
///
/// Sans ce verrou, trois refresh simultanés consommeraient trois tokens : le serveur,
/// qui détecte le rejeu d'un token déjà utilisé (one-time use), révoquerait toute la
/// famille et déconnecterait l'utilisateur pour rien.
library;

import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter/foundation.dart';

import 'dart:io';

import '../config/api_config.dart';
import 'token_storage.dart';

typedef SessionExpiredCallback = void Function();

class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.dio,
    required this.tokenStorage,
    required this.refreshSession,
    required this.onSessionExpired,
  });

  final Dio dio;
  final TokenStorage tokenStorage;
  final Future<void> Function() refreshSession;
  final SessionExpiredCallback onSessionExpired;

  /// Verrou : UNE SEULE tentative de refresh à la fois (concurrence-safe).
  Future<void>? _refreshing;

  @visibleForTesting
  bool get isRefreshing => _refreshing != null;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await tokenStorage.readAccessToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    super.onRequest(options, handler);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    // Un 401 sur l'URL de refresh elle-même = refresh invalide : on ne boucle pas.
    if (err.response?.statusCode != 401 ||
        _isRefreshRequest(err.requestOptions)) {
      handler.next(err);
      return;
    }

    try {
      await _singleFlightRefresh();
      // Refresh réussi : on rejoue la requête d'originale avec le nouveau token.
      final retry = await dio.fetch<dynamic>(err.requestOptions);
      handler.resolve(
        Response(
          requestOptions: err.requestOptions,
          statusCode: retry.statusCode,
          data: retry.data,
          headers: retry.headers,
        ),
      );
    } on DioException catch (e) {
      // Refresh impossible (réseau ou session révoquée) → session expirée.
      await tokenStorage.clear();
      onSessionExpired();
      handler.next(e);
    }
  }

  /// Point d'entrée du verrou de concurrence :
  /// le premier appelant crée le Future, les suivants attendent le même.
  Future<void> _singleFlightRefresh() {
    final inFlight = _refreshing;
    if (inFlight != null) return inFlight;

    final future = refreshSession().whenComplete(() => _refreshing = null);
    _refreshing = future;
    return future;
  }

  bool _isRefreshRequest(RequestOptions options) =>
      options.path.contains('/auth/refresh');
}

/// Fabrique le client Dio de l'application.
///
/// [refreshSession] est fourni par le repository d'authentification : il appelle
/// POST /auth/refresh (le cookie httpOnly part automatiquement, `credentials` ci-dessous).
Dio createApiDio({
  required TokenStorage tokenStorage,
  required Future<void> Function() refreshSession,
  required SessionExpiredCallback onSessionExpired,
  String? baseUrl,
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl ?? ApiConfig.baseUrl,
      connectTimeout: ApiConfig.connectTimeout,
      receiveTimeout: ApiConfig.receiveTimeout,
      // Le refresh token est un cookie httpOnly : il faut l'envoyer explicitement.
      // Sur mobile (non-web) Dio l'envoie via le cookie jar platforme si configuré ;
      // ici on s'appuie sur le fait que l'API accepte aussi l'en-tête pour les app mobiles.
      contentType: 'application/json',
      headers: {'Accept': 'application/json'},
    ),
  );

  dio.interceptors.add(
    AuthInterceptor(
      dio: dio,
      tokenStorage: tokenStorage,
      refreshSession: refreshSession,
      onSessionExpired: onSessionExpired,
    ),
  );

  // Le refresh token est un cookie httpOnly posé par l'API : sans ce manager,
  // Dio ne l'enverrait jamais sur /auth/refresh et le rafraîchissement échouerait
  // toujours en 401 sur mobile.
  dio.interceptors.add(
    CookieManager(
      PersistCookieJar(
        storage: FileStorage('${Directory.systemTemp.path}/.qa_cookies'),
      ),
    ),
  );
  return dio;
}
