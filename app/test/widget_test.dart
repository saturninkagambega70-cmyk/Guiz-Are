/// Tests de démarrage : l'app se construit sans crash avec des dépendances
/// injectées (aucun réseau, storage en mémoire) et le splash n'est jamais une
/// impasse — il doit conduire à /login (sans session) ou /courses (avec).
///
/// Les tests métier approfondis sont dans `test/auth_bloc_test.dart` et
/// `test/courses_bloc_test.dart` (F11 : bloc_test).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:quizarena/core/di/injection.dart';
import 'package:quizarena/core/error/failure.dart';
import 'package:quizarena/core/network/token_storage.dart';
import 'package:quizarena/features/auth/domain/auth_repository.dart';
import 'package:quizarena/features/auth/domain/user.dart';
import 'package:quizarena/features/auth/presentation/auth_bloc.dart';
import 'package:quizarena/main.dart';

/// Repository factice : la session est décidée par le test, sans Dio ni storage.
class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({this.restoredUser});

  final User? restoredUser;

  @override
  Future<Result<User>> restoreSession() async {
    final user = restoredUser;
    if (user == null) {
      return const Err(
        Failure(type: FailureType.unauthorized, message: 'No session'),
      );
    }
    return Success(user);
  }

  @override
  Future<Result<AuthSession>> login(Credentials credentials) async =>
      const Err(Failure(type: FailureType.unauthorized, message: 'fake'));

  @override
  Future<Result<AuthSession>> register(RegisterInput input) async =>
      const Err(Failure(type: FailureType.unauthorized, message: 'fake'));

  @override
  Future<Result<void>> refresh() async =>
      const Err(Failure(type: FailureType.unauthorized, message: 'fake'));

  @override
  Future<Result<void>> logout() async => const Success(null);

  @override
  Future<bool> hasToken() async => restoredUser != null;
}

Future<void> _boot(WidgetTester tester, {AuthRepository? authRepository}) async {
  await resetDependencies();
  SharedPreferences.setMockInitialValues({});
  configureDependencies(
    overrides: InjectionOverrides(
      tokenStorage: InMemoryTokenStorage(),
      authRepository: authRepository,
      prefs: await SharedPreferences.getInstance(),
    ),
  );
  getIt<AuthBloc>().add(const AuthStarted());

  await tester.pumpWidget(const QuizArenaApp());
  // Pas de pumpAndSettle : le CircularProgressIndicator tourne en boucle.
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('sans session : le splash est quitté → catalogue public', (
    tester,
  ) async {
    await _boot(tester);

    expect(
      find.text('QuizArena'),
      findsNothing,
      reason: 'le splash doit avoir été quitté une fois la session résolue',
    );
    expect(find.text('Courses'), findsOneWidget);

    await resetDependencies();
  });

  testWidgets('avec une session valide : le splash est quitté → mes cours', (
    tester,
  ) async {
    await _boot(
      tester,
      authRepository: _FakeAuthRepository(
        restoredUser: const User(
          id: 'u1',
          email: 'alice@quizarena.dev',
          displayName: 'Alice',
          role: UserRole.student,
        ),
      ),
    );

    expect(find.text('QuizArena'), findsNothing, reason: 'le splash doit avoir été quitté');
    expect(find.text('Courses'), findsOneWidget);

    await resetDependencies();
  });
}
