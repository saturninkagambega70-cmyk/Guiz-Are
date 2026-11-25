/// Test de démarrage : l'app se construit sans crash avec des dépendances
/// injectées (aucun réseau, storage en mémoire).
///
/// Les tests métier approfondis sont dans `test/auth_bloc_test.dart` et
/// `test/courses_bloc_test.dart` (F11 : bloc_test).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quizarena/core/di/injection.dart';
import 'package:quizarena/core/network/token_storage.dart';
import 'package:quizarena/features/auth/presentation/auth_bloc.dart';
import 'package:quizarena/main.dart';

void main() {
  testWidgets('QuizArena démarre et affiche le splash sans session', (
    tester,
  ) async {
    await resetDependencies();
    SharedPreferences.setMockInitialValues({});
    configureDependencies(
      overrides: InjectionOverrides(
        tokenStorage: InMemoryTokenStorage(),
        prefs: await SharedPreferences.getInstance(),
      ),
    );
    getIt<AuthBloc>().add(const AuthStarted());

    await tester.pumpWidget(const QuizArenaApp());
    await tester.pump();

    expect(find.text('QuizArena'), findsOneWidget);

    await resetDependencies();
  });
}
