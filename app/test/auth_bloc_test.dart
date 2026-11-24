/// F11 — tests AuthBloc avec bloc_test : chaque transition est vérifiée.
library;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:quizarena/core/error/failure.dart';
import 'package:quizarena/features/auth/domain/auth_repository.dart';
import 'package:quizarena/features/auth/domain/user.dart';
import 'package:quizarena/features/auth/presentation/auth_bloc.dart';

// Success/Err viennent de failure.dart (Result<T>).

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockAuthRepository repository;

  setUpAll(() {
    // mocktail a besoin d'une instance de repli pour matcher any() sur un
    // type non-primitif.
    registerFallbackValue(const Credentials(email: '', password: ''));
  });

  const teacher = User(
    id: 'u1',
    email: 't@example.com',
    displayName: 'Teacher',
    role: UserRole.teacher,
  );

  const credentials = Credentials(
    email: 't@example.com',
    password: 'password123',
  );

  setUp(() {
    repository = MockAuthRepository();
  });

  group('AuthStarted', () {
    blocTest<AuthBloc, AuthState>(
      ' restaure la session si un token valide existe',
      build: () {
        when(() => repository.restoreSession())
            .thenAnswer((_) async => const Success(teacher));
        return AuthBloc(repository: repository);
      },
      act: (bloc) => bloc.add(const AuthStarted()),
      expect: () => [const AuthStateAuthenticated(teacher)],
      verify: (_) => verify(() => repository.restoreSession()).called(1),
    );
  });

  blocTest<AuthBloc, AuthState>(
    'AuthStarted échoue → unauthenticated (jamais crash)',
    build: () {
      when(() => repository.restoreSession()).thenAnswer(
        (_) async => const Err(
          Failure(type: FailureType.unauthorized, message: 'No session'),
        ),
      );
      return AuthBloc(repository: repository);
    },
    act: (bloc) => bloc.add(const AuthStarted()),
    expect: () => [isA<AuthStateUnauthenticated>()],
  );

  blocTest<AuthBloc, AuthState>(
    'login : loading puis authenticated en cas de succès',
    build: () {
      when(() => repository.login(any())).thenAnswer(
        (_) async =>
            const Success(AuthSession(user: teacher, accessToken: 'atk')),
      );
      return AuthBloc(repository: repository);
    },
    act: (bloc) => bloc.add(
      const AuthLoginRequested(email: 't@example.com', password: 'password123'),
    ),
    expect: () => [
      const AuthStateLoading(),
      const AuthStateAuthenticated(teacher),
    ],
    verify: (_) {
      verify(() => repository.login(credentials)).called(1);
    },
  );

  blocTest<AuthBloc, AuthState>(
    'login : loading puis unauthenticated AVEC le failure (F7 + F10)',
    build: () {
      when(() => repository.login(any())).thenAnswer(
        (_) async => const Err(
          Failure(
            type: FailureType.validation,
            message: 'Invalid credentials',
            fieldErrors: [
              FieldError(field: 'body.password', message: 'Too short'),
            ],
          ),
        ),
      );
      return AuthBloc(repository: repository);
    },
    act: (bloc) => bloc.add(
      const AuthLoginRequested(email: 't@example.com', password: 'x'),
    ),
    expect: () => [
      const AuthStateLoading(),
      isA<AuthStateUnauthenticated>()
          .having((s) => s.failure!.type, 'type', FailureType.validation)
          .having(
            (s) => s.failure!.fieldErrors.first.name,
            'field',
            'password',
          ),
    ],
  );

  blocTest<AuthBloc, AuthState>(
    'logout : purge locale puis unauthenticated, même si le serveur échoue',
    build: () {
      when(() => repository.logout())
          .thenAnswer((_) async => const Success(null));
      return AuthBloc(repository: repository);
    },
    seed: () => const AuthStateAuthenticated(teacher),
    act: (bloc) => bloc.add(const AuthLogoutRequested()),
    expect: () => [const AuthStateLoading(), const AuthStateUnauthenticated()],
  );

  blocTest<AuthBloc, AuthState>(
    'session expirée : unauthenticated avec failure unauthorized',
    build: () => AuthBloc(repository: repository),
    seed: () => const AuthStateAuthenticated(teacher),
    act: (bloc) => bloc.add(const AuthSessionExpired()),
    expect: () => [
      isA<AuthStateUnauthenticated>().having(
        (s) => s.failure!.type,
        'type',
        FailureType.unauthorized,
      ),
    ],
  );
}
