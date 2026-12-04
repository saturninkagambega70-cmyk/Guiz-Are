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
import '../../features/certificates/presentation/certificate_verify_page.dart';
import '../../features/challenges/presentation/challenge_create_page.dart';
import '../../features/challenges/presentation/challenge_page.dart';
import '../../features/challenges/presentation/challenges_page.dart';
import '../../features/courses/presentation/course_curriculum_page.dart';
import '../../features/lessons/presentation/lesson_page.dart';
import '../../features/courses/presentation/courses_page.dart';
import '../../features/landing/presentation/landing_page.dart';
import '../../features/quizzes/presentation/live_quiz_page.dart';
import '../../features/quizzes/presentation/quiz_take_page.dart';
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

      final location = state.matchedLocation;
      final onPublic =
          location == '/' ||
          location == '/login' ||
          location == '/register' ||
          location == '/splash' ||
          location.startsWith('/verify') ||
          location == '/courses' ||
          RegExp(r'^/courses/[^/]+$').hasMatch(location);

      // Tant que la session n'est pas résolue, on reste sur le splash : jamais de
      // clignotement vers login puis vers home au démarrage.
      //
      // ATTENTION : il faut distinguer le splash (salle d'attente légitime) des
      // autres routes publiques. Traiter /splash comme "public" et renvoyer null
      // ici laissait l'app FIGÉE sur le spinner : le splash devenait une impasse
      // dans les deux sens (connecté comme non connecté).
      if (status == AuthStatus.unknown) {
        if (onPublic) return null; // /login, /register ou /splash : on ne bouge pas
        return '/splash'; // route protégée demandée avant résolution → attendre
      }

      // Le splash n'est qu'une salle d'attente : dès que la session est résolue,
      // on redirige vers l'accueil public ou l'espace apprenant.
      if (location == '/splash') {
        return status == AuthStatus.authenticated ? '/courses' : '/';
      }

      // Non connecté : toute route protégée est redirigée vers login (la garde).
      if (status == AuthStatus.unauthenticated && !onPublic) {
        // `from` permet de revenir à la page demandée après le login.
        return '/login?from=${Uri.encodeComponent(location)}';
      }

      // Connecté : on n'autorise pas à rester sur login/register.
      if (status == AuthStatus.authenticated &&
          (location == '/login' || location == '/register')) {
        return '/courses';
      }

      return null; // aucune redirection
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const LandingPage()),
      GoRoute(path: '/splash', builder: (context, state) => const SplashPage()),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterPage(),
      ),
      GoRoute(
        path: '/verify',
        builder: (context, state) => const CertificateVerifyPage(),
      ),
      GoRoute(
        path: '/verify/:code',
        builder: (context, state) => CertificateVerifyPage(code: state.pathParameters['code']),
      ),
      GoRoute(
        path: '/courses',
        builder: (context, state) => const CoursesPage(),
      ),
      GoRoute(
        path: '/courses/:courseId',
        builder: (context, state) =>
            CourseCurriculumPage(courseId: state.pathParameters['courseId']!),
      ),
      GoRoute(
        path: '/courses/:courseId/quizzes',
        builder: (context, state) =>
            QuizzesPage(courseId: state.pathParameters['courseId']!),
      ),
      GoRoute(
        path: '/courses/:courseId/challenges',
        builder: (context, state) =>
            ChallengesPage(courseId: state.pathParameters['courseId']!),
      ),
      GoRoute(
        path: '/courses/:courseId/challenges/new',
        builder: (context, state) =>
            ChallengeCreatePage(courseId: state.pathParameters['courseId']!),
      ),
      GoRoute(
        path: '/courses/:courseId/challenges/:challengeId',
        builder: (context, state) =>
            ChallengePage(challengeId: state.pathParameters['challengeId']!),
      ),
      GoRoute(
        path: '/courses/:courseId/lessons/:lessonId',
        builder: (context, state) =>
            LessonPage(lessonId: state.pathParameters['lessonId']!),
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
