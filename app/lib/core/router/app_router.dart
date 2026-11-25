/// F5 — Navigation déclarative (go_router) avec GARDE de route pilotée par l'état d'auth.
///
/// La règle : une route protégée est inaccessible tant que AuthBloc n'a pas émis
/// AuthStateAuthenticated. L'état d'auth EST la source de vérité (pas un booléen local).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/auth_bloc.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/auth/presentation/register_page.dart';
import '../../features/courses/presentation/courses_page.dart';
import '../../features/quizzes/presentation/quiz_take_page.dart';
import '../../features/quizzes/presentation/live_quiz_page.dart';
import '../../features/quizzes/presentation/quizzes_page.dart';
import '../../features/splash/splash_page.dart';

/// États observés par le redirecteur.
enum AuthStatus { unknown, unauthenticated, authenticated }

GoRouter createRouter(AuthBloc authBloc) {
  // Le redirecteur est notifié par le stream du bloc : go_router sait reconstruire.
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: GoRouterRefreshStream(authBloc.stream),
    redirect: (context, state) {
      final authState = authBloc.state;
      final status = switch (authState) {
        AuthStateAuthenticated() => AuthStatus.authenticated,
        AuthStateUnknown() || AuthStateLoading() => AuthStatus.unknown,
        AuthStateUnauthenticated() => AuthStatus.unauthenticated,
      };

      final onPublic =
          state.matchedLocation == '/login' ||
          state.matchedLocation == '/register' ||
          state.matchedLocation == '/splash';

      // Tant que la session n'est pas résolue, on reste sur le splash : jamais de
      // clignotement vers login puis vers home au démarrage.
      if (status == AuthStatus.unknown) {
        return state.matchedLocation == '/splash' ? null : '/splash';
      }

      // Non connecté : toute route protégée est redirigée vers login (la garde).
      if (status == AuthStatus.unauthenticated && !onPublic) {
        // `from` permet de revenir à la page demandée après le login.
        return '/login?from=${Uri.encodeComponent(state.matchedLocation)}';
      }

      // Connecté : on n'autorise pas à rester sur login/register.
      if (status == AuthStatus.authenticated &&
          (state.matchedLocation == '/login' ||
              state.matchedLocation == '/register')) {
        return '/courses';
      }

      return null; // aucune redirection
    },
    routes: [
      GoRoute(path: '/splash', builder: (context, state) => const SplashPage()),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterPage(),
      ),
      GoRoute(
        path: '/courses',
        builder: (context, state) => const CoursesPage(),
      ),
      GoRoute(
        path: '/courses/:courseId/quizzes',
        builder: (context, state) =>
            QuizzesPage(courseId: state.pathParameters['courseId']!),
      ),
      GoRoute(
        path: '/attempts/:attemptId',
        builder: (context, state) =>
            QuizTakePage(attemptId: state.pathParameters['attemptId']!),
      ),
      GoRoute(
        path: '/quizzes/:quizId/take',
        builder: (context, state) =>
            QuizTakePage.byQuizId(quizId: state.pathParameters['quizId']!),
      ),
      GoRoute(
        // AD1 — quiz en direct (temps réel).
        path: '/courses/:courseId/quizzes/:quizId/live',
        builder: (context, state) =>
            LiveQuizPage(quizId: state.pathParameters['quizId']!),
      ),
    ],
    errorBuilder: (context, state) =>
        NotFoundPage(location: state.matchedLocation),
  );
}

/// Adapte un Stream Bloc au Listenable attendu par go_router.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    _subscription = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
