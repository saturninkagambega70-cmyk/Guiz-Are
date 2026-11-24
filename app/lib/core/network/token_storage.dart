/// F6 — Tokens en stockage sécurisé (keystore/Keychain via flutter_secure_storage).
///
/// Le access token est lu par l'intercepteur réseau ; le refresh token reste dans un
/// cookie httpOnly posé par l'API (il n'est JAMAIS manipule par le client : le navigateur
/// / l'OS l'envoie automatiquement avec `credentials: 'include'`).
///
/// Cote Flutter, seul l'access token est donc stocké ici.
library;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class TokenStorage {
  Future<String?> readAccessToken();
  Future<void> writeAccessToken(String token);
  Future<void> clear();
}

/// Implémentation réelle : Android Keystore / iOS Keychain.
final class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          // flutter_secure_storage v11 : le chiffrement AES-GCM avec enveloppement
          // RSA-OAEP est DÉFAUT sur Android (l'option encryptedSharedPreferences
          // de v10 a été retirée — rien à configurer pour être en keystore).
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );

  final FlutterSecureStorage _storage;

  static const _key = 'qa_access_token';

  @override
  Future<String?> readAccessToken() => _storage.read(key: _key);

  @override
  Future<void> writeAccessToken(String token) =>
      _storage.write(key: _key, value: token);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Implémentation en mémoire, utilisée par les tests unitaires.
/// (Aucune dépendance plateforme : les tests de bloc tournent sans émulateur.)
class InMemoryTokenStorage implements TokenStorage {
  String? _token;

  @override
  Future<String?> readAccessToken() async => _token;

  @override
  Future<void> writeAccessToken(String token) async => _token = token;

  @override
  Future<void> clear() async => _token = null;
}
