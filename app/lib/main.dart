/// Point d'entrée QuizArena.
///
/// Ordre de démarrage (aucun écran ne s'affiche avant que les dépendances
/// soient prêtes) :
///   1. configureDependencies (F4 — get_it, composition root unique) ;
///   2. AuthStarted → restauration du token depuis le storage sécurisé (F6) ;
///   3. runApp avec MultiBlocProvider + le routeur (F5, garde d'auth).
library;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'core/di/injection.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/auth_bloc.dart';
import 'features/courses/presentation/courses_bloc.dart';
import 'features/quizzes/presentation/quizzes_bloc.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // F4 : composition root. onSessionExpired → AuthSessionExpired → le
  // routeur redirige vers /login (F5).
  configureDependencies(
    onSessionExpired: () => getIt<AuthBloc>().add(const AuthSessionExpired()),
  );

  // Démarre la restauration de session AVANT le premier frame : le splash
  // reste affiché jusqu'à ce que le state ne soit plus "unknown".
  getIt<AuthBloc>().add(const AuthStarted());

  runApp(const QuizArenaApp());
}

class QuizArenaApp extends StatefulWidget {
  const QuizArenaApp({super.key});

  @override
  State<QuizArenaApp> createState() => _QuizArenaAppState();
}

class _QuizArenaAppState extends State<QuizArenaApp> {
  late final _router = createRouter(getIt<AuthBloc>());

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>.value(value: getIt<AuthBloc>()),
        BlocProvider<CoursesBloc>(
          create: (_) => CoursesBloc(repository: getIt<CourseRepository>()),
        ),
        BlocProvider<QuizzesBloc>(
          create: (_) => QuizzesBloc(repository: getIt<QuizRepository>()),
        ),
      ],
      child: MaterialApp.router(
        title: 'QuizArena',
        debugShowCheckedModeBanner: false,
        // Thème QuizArena (voir core/theme/) : jetons uniques, Lato,
        // angles à 0, bordures 3px et corps de texte ≥ 18px.
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        routerConfig: _router,
      ),
    );
  }
}
