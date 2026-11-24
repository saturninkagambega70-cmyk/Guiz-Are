/// Couche DOMAIN — contrat du repository (F3).
/// Le domaine ne connaît NI Dio NI Flutter : seulement Result et Failure.
library;

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import 'user.dart';

class Credentials extends Equatable {
  const Credentials({required this.email, required this.password});
  final String email;
  final String password;

  @override
  List<Object?> get props => [email, password];
}

class RegisterInput extends Equatable {
  const RegisterInput({
    required this.email,
    required this.password,
    required this.displayName,
    required this.role,
  });

  final String email;
  final String password;
  final String displayName;
  final UserRole role;

  @override
  List<Object?> get props => [email, password, displayName, role];
}

/// Ce que renvoie l'API : l'utilisateur + son access token.
class AuthSession extends Equatable {
  const AuthSession({required this.user, required this.accessToken});
  final User user;
  final String accessToken;

  @override
  List<Object?> get props => [user, accessToken];
}

abstract interface class AuthRepository {
  Future<Result<AuthSession>> login(Credentials credentials);

  Future<Result<AuthSession>> register(RegisterInput input);

  /// Refresh le token (POST /auth/refresh avec le cookie httpOnly).
  /// Appelé par l'intercepteur Dio, et par le boot de l'app.
  Future<Result<void>> refresh();

  /// Restaure la session au démarrage : /auth/me avec le token stocké.
  /// Si le token est expiré, tente un refresh (le garde de route en a besoin).
  Future<Result<User>> restoreSession();

  Future<Result<void>> logout();

  /// État local : y a-t-il un token en storage (l'intercepteur en a besoin).
  Future<bool> hasToken();
}
