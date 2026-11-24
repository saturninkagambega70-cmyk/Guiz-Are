/// Couche PRESENTATION — AuthBloc (F2 : BLoC pour l'état applicatif, aucune logique métier
/// dans les widgets).
///
/// États modélisés explicitement (F7) : chaque transition est une classe distincte,
/// ce qui rend les tests bloc_test triviaux et la soutenance facile à expliquer.
library;

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failure.dart';
import '../domain/auth_repository.dart';
import '../domain/user.dart';

// ------------------------------------------------------------------ Events

sealed class AuthEvent extends Equatable {
  const AuthEvent();
  @override
  List<Object?> get props => [];
}

/// Démarre la session au lancement de l'app (restoreSession depuis le storage).
class AuthStarted extends AuthEvent {
  const AuthStarted();
}

class AuthLoginRequested extends AuthEvent {
  const AuthLoginRequested({required this.email, required this.password});
  final String email;
  final String password;
  @override
  List<Object?> get props => [email, password];
}

class AuthRegisterRequested extends AuthEvent {
  const AuthRegisterRequested({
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

class AuthLogoutRequested extends AuthEvent {
  const AuthLogoutRequested();
}

/// Émis par le routeur quand l'intercepteur détecte une session expirée
/// (refresh impossible). Ramène l'utilisateur au login SANS crash.
class AuthSessionExpired extends AuthEvent {
  const AuthSessionExpired();
}

// ------------------------------------------------------------------ States

sealed class AuthState extends Equatable {
  const AuthState();
  @override
  List<Object?> get props => [];
}

/// Pas encore d'information : le storage est en cours de lecture (splash).
class AuthStateUnknown extends AuthState {
  const AuthStateUnknown();
}

/// Aucune session valide → écrans de connexion/inscription.
class AuthStateUnauthenticated extends AuthState {
  const AuthStateUnauthenticated({this.failure});
  final Failure? failure;
  @override
  List<Object?> get props => [failure];
}

/// Opération en cours (login/register/logout) : bouton désactivé + spinner (F7).
class AuthStateLoading extends AuthState {
  const AuthStateLoading();
}

/// Session valide → routes protégées ouvertes.
class AuthStateAuthenticated extends AuthState {
  const AuthStateAuthenticated(this.user);
  final User user;
  @override
  List<Object?> get props => [user];
}

// ------------------------------------------------------------------ Bloc

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc({required this.repository}) : super(const AuthStateUnknown()) {
    on<AuthStarted>(_onStarted);
    on<AuthLoginRequested>(_onLogin);
    on<AuthRegisterRequested>(_onRegister);
    on<AuthLogoutRequested>(_onLogout);
    on<AuthSessionExpired>(_onSessionExpired);
  }

  final AuthRepository repository;

  Future<void> _onStarted(AuthStarted event, Emitter<AuthState> emit) async {
    final result = await repository.restoreSession();
    result.fold(
      (failure) => emit(const AuthStateUnauthenticated()),
      (user) => emit(AuthStateAuthenticated(user)),
    );
  }

  Future<void> _onLogin(
    AuthLoginRequested event,
    Emitter<AuthState> emit,
  ) async {
    // F7 : état loading explicite pendant la requête réseau.
    emit(const AuthStateLoading());
    final result = await repository.login(
      Credentials(email: event.email.trim(), password: event.password),
    );
    result.fold(
      // Le failure est TRANSMIS à l'écran : il affiche le message et les erreurs
      // de champ 422 à côté de chaque input (F10).
      (failure) => emit(AuthStateUnauthenticated(failure: failure)),
      (session) => emit(AuthStateAuthenticated(session.user)),
    );
  }

  Future<void> _onRegister(
    AuthRegisterRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthStateLoading());
    final result = await repository.register(
      RegisterInput(
        email: event.email.trim(),
        password: event.password,
        displayName: event.displayName.trim(),
        role: event.role,
      ),
    );
    result.fold(
      (failure) => emit(AuthStateUnauthenticated(failure: failure)),
      (session) => emit(AuthStateAuthenticated(session.user)),
    );
  }

  Future<void> _onLogout(
    AuthLogoutRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthStateLoading());
    await repository.logout();
    // Même si le serveur était injoignable, le local est purgé : déconnecté.
    emit(const AuthStateUnauthenticated());
  }

  Future<void> _onSessionExpired(
    AuthSessionExpired event,
    Emitter<AuthState> emit,
  ) async {
    // On ne repasse par le loading : c'est une coupure, pas une action utilisateur.
    if (state is! AuthStateUnauthenticated) {
      emit(
        const AuthStateUnauthenticated(
          failure: Failure(
            type: FailureType.unauthorized,
            message: 'Your session expired',
          ),
        ),
      );
    }
  }
}
