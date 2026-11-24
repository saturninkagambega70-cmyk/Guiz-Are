/// F13 — L'URL de l'API vient de la configuration (--dart-define), JAMAIS codée en dur.
///
///   flutter run --dart-define=API_URL=http://10.0.2.2:4000
///   flutter build apk --dart-define=API_URL=https://quizarena-api.onrender.com
///
/// Aucun domaine d'API n'apparaît dans le source (vérifiable par simple recherche).
abstract final class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://10.0.2.2:4000',
  );

  /// Temps d'attente réseau par défaut, exprimé en Duration pour Dio.
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 20);
}
