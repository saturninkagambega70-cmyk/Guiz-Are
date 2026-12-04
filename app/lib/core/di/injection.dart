/// F4 — Composition root UNIQUE : tout est enregistré ici, une seule fois.
///
/// Aucun `get_it` n'est appelé ailleurs dans le projet — c'est ce qui rend le
/// remplacement d'une implémentation (mock en test, vrai en prod) trivial.
library;

import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/data/auth_repository_impl.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/auth_bloc.dart';
import '../../features/challenges/data/challenge_repository_impl.dart';
import '../../features/lessons/data/lesson_repository.dart';
import '../../features/challenges/presentation/challenges_bloc.dart';
import '../../features/courses/data/course_repository_impl.dart';
import '../../features/courses/presentation/courses_bloc.dart';
import '../../features/quizzes/data/quiz_repository_impl.dart';
import '../../features/quizzes/presentation/quizzes_bloc.dart';
import '../network/api_client.dart';
import '../network/token_storage.dart';

final GetIt getIt = GetIt.instance;

/// Dépendances injectables pour les tests (storage en mémoire, dio falsifié...).
class InjectionOverrides {
  final TokenStorage? tokenStorage;
  final Dio? dio;
  final AuthRepository? authRepository;
  final CourseRepository? courseRepository;
  final QuizRepository? quizRepository;
  final SharedPreferences? prefs;

  const InjectionOverrides({
    this.tokenStorage,
    this.dio,
    this.authRepository,
    this.courseRepository,
    this.quizRepository,
    this.prefs,
  });
}

/// [onSessionExpired] est branché sur l'événement AuthSessionExpired du bloc :
/// un refresh impossible déconnecte proprement au lieu de laisser l'app en 401
/// silencieux.
void configureDependencies({
  InjectionOverrides overrides = const InjectionOverrides(),
  void Function()? onSessionExpired,
}) {
  // En test, on purifie pour éviter les fuites entre suites.
  if (getIt.isRegistered<Dio>()) {
    getIt.reset();
  }

  // --- Storage (F6) ---
  getIt.registerSingleton<TokenStorage>(
    overrides.tokenStorage ?? SecureTokenStorage(),
  );
  // F9 : SharedPreferences pour le cache de listes (pas de secrets).
  final prefsFuture = overrides.prefs != null
      ? Future.value(overrides.prefs!)
      : SharedPreferences.getInstance();
  getIt.registerSingletonAsync<SharedPreferences>(() => prefsFuture);

  _finishDeps(overrides, onSessionExpired);
}

/// À appeler une fois les dépendances synchronisées (DIO + Storage accessibles).
void _finishDeps(
  InjectionOverrides overrides,
  void Function()? onSessionExpired,
) {
  // --- Dio + intercepteur de refresh (F6) ---
  final dio =
      overrides.dio ??
      createApiDio(
        tokenStorage: getIt<TokenStorage>(),
        // Circuit : repository → refresh → storage. Le repository a besoin du
        // dio qui a besoin du refresh du repository : late binding via getIt.
        refreshSession: () => getIt<AuthRepository>().refresh().then((r) {
          if (r.isFailure) {
            throw Exception(r.failureOrNull?.message ?? 'refresh failed');
          }
        }),
        onSessionExpired: () => onSessionExpired?.call(),
      );
  getIt.registerSingleton<Dio>(dio);

  // --- Repositories ---
  getIt.registerSingleton<AuthRepository>(
    overrides.authRepository ??
        DioAuthRepository(dio: dio, tokenStorage: getIt<TokenStorage>()),
  );
  getIt.registerSingleton<CourseRepository>(
    overrides.courseRepository ??
        DioCourseRepository(
          dio: dio,
          prefs: getIt.getAsync<SharedPreferences>(),
        ),
  );
  getIt.registerSingleton<QuizRepository>(
    overrides.quizRepository ?? DioQuizRepository(dio: dio),
  );
  getIt.registerSingleton<ChallengeRepository>(
    DioChallengeRepository(dio: dio),
  );
  getIt.registerSingleton<LessonRepository>(
    DioLessonRepository(dio: dio),
  );

  // --- Blocs (singletons : un seul état de session par app) ---
  if (!getIt.isRegistered<AuthBloc>()) {
    getIt.registerSingleton<AuthBloc>(
      AuthBloc(repository: getIt<AuthRepository>()),
    );
  }
}

/// À appeler dans les tests pour repartir d'une page blanche.
Future<void> resetDependencies() => getIt.reset();
