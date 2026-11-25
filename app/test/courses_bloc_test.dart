/// F11 — tests CoursesBloc : debounce du transformer (F8), join optimiste
/// avec rollback, et les 4 états F7.
library;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:quizarena/core/error/failure.dart';
import 'package:quizarena/features/courses/presentation/courses_bloc.dart';

class MockCourseRepository extends Mock implements CourseRepository {}

void main() {
  late MockCourseRepository repository;

  const math = Course(
    id: 'c1',
    code: 'MWD4XK',
    name: 'Mathematics',
    description: 'Algebra',
    studentCount: 12,
  );

  const physics = Course(
    id: 'c2',
    code: 'PHY77A',
    name: 'Physics',
    description: '',
    studentCount: 3,
  );

  setUp(() {
    repository = MockCourseRepository();
  });

  blocTest<CoursesBloc, CoursesState>(
    'CoursesStarted : loading puis loaded',
    build: () {
      when(() => repository.cachedCourses()).thenAnswer((_) async => null);
      when(() => repository.fetchMyCourses(page: 1, search: null))
          .thenAnswer((_) async => const Success([math]));
      return CoursesBloc(repository: repository);
    },
    act: (bloc) => bloc.add(const CoursesStarted()),
    expect: () => [
      const CoursesLoading(),
      const CoursesLoaded(courses: [math]),
    ],
  );

  blocTest<CoursesBloc, CoursesState>(
    'aucun cours → CoursesEmpty (distinct de l\'erreur, F7)',
    build: () {
      when(() => repository.cachedCourses()).thenAnswer((_) async => null);
      when(() => repository.fetchMyCourses(page: 1, search: null))
          .thenAnswer((_) async => const Success([]));
      return CoursesBloc(repository: repository);
    },
    act: (bloc) => bloc.add(const CoursesStarted()),
    expect: () => [const CoursesLoading(), const CoursesEmpty()],
  );

  blocTest<CoursesBloc, CoursesState>(
    'échec réseau → CoursesError portant le Failure (F7 : retry possible)',
    build: () {
      when(() => repository.cachedCourses()).thenAnswer((_) async => null);
      when(() => repository.fetchMyCourses(page: 1, search: null)).thenAnswer(
        (_) async => const Err(
          Failure(type: FailureType.network, message: 'No connection'),
        ),
      );
      return CoursesBloc(repository: repository);
    },
    act: (bloc) => bloc.add(const CoursesStarted()),
    expect: () => [
      const CoursesLoading(),
      isA<CoursesError>().having(
        (s) => s.failure.type,
        'type',
        FailureType.network,
      ),
    ],
  );

  blocTest<CoursesBloc, CoursesState>(
    'recherche : le transformer debounce (300 ms) ne déclenche QU\'UNE requête',
    build: () {
      when(
        () => repository.fetchMyCourses(page: 1, search: any(named: 'search')),
      ).thenAnswer((_) async => const Success([math]));
      return CoursesBloc(repository: repository);
    },
    act: (bloc) => bloc
      ..add(const CoursesSearchChanged('m'))
      ..add(const CoursesSearchChanged('ma'))
      ..add(const CoursesSearchChanged('mat')),
    wait: const Duration(milliseconds: 500),
    verify: (_) {
      // 3 frappes → 1 seule requête réseau avec la dernière valeur stabilisée.
      verify(() => repository.fetchMyCourses(page: 1, search: 'mat')).called(1);
      verifyNever(() => repository.fetchMyCourses(page: 1, search: 'm'));
      verifyNever(() => repository.fetchMyCourses(page: 1, search: 'ma'));
    },
  );

  blocTest<CoursesBloc, CoursesState>(
    'join optimiste : le cours apparaît AVANT la réponse serveur, puis se confirme',
    build: () {
      when(() => repository.cachedCourses()).thenAnswer((_) async => null);
      when(() => repository.fetchMyCourses(page: 1, search: null))
          .thenAnswer((_) async => const Success([math]));
      when(() => repository.joinByCode('PHY77A'))
          .thenAnswer((_) async => const Success(physics));
      return CoursesBloc(repository: repository);
    },
    seed: () => const CoursesLoaded(courses: [math]),
    act: (bloc) => bloc.add(const CoursesJoinRequested('phy77a')),
    expect: () => [
      // 1. optimiste : joining immédiat
      isA<CoursesLoaded>().having((s) => s.isJoining, 'isJoining', true).having(
        (s) => s.courses,
        'courses',
        const [math],
      ),
      // 2. confirmé par le serveur : cours réel ajouté, joinSuccess
      isA<CoursesLoaded>()
          .having((s) => s.isJoining, 'isJoining', false)
          .having((s) => s.joinSuccess, 'joinSuccess', true)
          .having((s) => s.courses, 'courses', [physics, math]),
    ],
    verify: (_) {
      verify(() => repository.joinByCode('PHY77A')).called(1);
    },
  );

  blocTest<CoursesBloc, CoursesState>(
    'join refusé (code invalide) → ROLLBACK à l\'état d\'avant + failure',
    build: () {
      when(() => repository.cachedCourses()).thenAnswer((_) async => null);
      when(() => repository.fetchMyCourses(page: 1, search: null))
          .thenAnswer((_) async => const Success([math]));
      when(() => repository.joinByCode('BADCODE')).thenAnswer(
        (_) async => const Err(
          Failure(
            type: FailureType.notFound,
            message: 'No course with this code',
          ),
        ),
      );
      return CoursesBloc(repository: repository);
    },
    seed: () => const CoursesLoaded(courses: [math]),
    act: (bloc) => bloc.add(const CoursesJoinRequested('badcode')),
    expect: () => [
      // optimiste
      isA<CoursesLoaded>().having((s) => s.isJoining, 'isJoining', true),
      // rollback : la liste d'origine est restaurée, l'erreur est exposée
      isA<CoursesLoaded>()
          .having((s) => s.isJoining, 'isJoining', false)
          .having((s) => s.courses, 'courses', const [math])
          .having((s) => s.joinFailure!.type, 'failure', FailureType.notFound),
    ],
  );

  group('F9 — cache-then-network', () {
    blocTest<CoursesBloc, CoursesState>(
      'cache valide → affiché IMMÉDIATEMENT sans spinner (démarrage offline)',
      build: () {
        when(() => repository.cachedCourses())
            .thenAnswer((_) async => const [math]);
        when(() => repository.fetchMyCourses(page: 1, search: ''))
            .thenAnswer((_) async => const Success([math]));
        return CoursesBloc(repository: repository);
      },
      act: (bloc) => bloc.add(const CoursesStarted()),
      expect: () => [
        // 1. Cache affiché IMMÉDIATEMENT.
        isA<CoursesLoaded>()
            .having((s) => s.isFromCache, 'isFromCache', isTrue)
            .having((s) => s.courses, 'courses', const [math]),
        // 2. Puis confirmation du réseau (isFromCache false).
        isA<CoursesLoaded>().having(
          (s) => s.isFromCache,
          'isFromCache',
          isFalse,
        ),
      ],
      verify: (_) => verify(() => repository.cachedCourses()).called(1),
    );

    blocTest<CoursesBloc, CoursesState>(
      'réseau KO → on GARDE le cache (utilisable hors ligne)',
      build: () {
        when(() => repository.cachedCourses())
            .thenAnswer((_) async => const [math]);
        when(() => repository.fetchMyCourses(page: 1, search: '')).thenAnswer(
          (_) async => const Err(
            Failure(type: FailureType.network, message: 'No connection'),
          ),
        );
        return CoursesBloc(repository: repository);
      },
      act: (bloc) => bloc.add(const CoursesStarted()),
      expect: () => [
        isA<CoursesLoaded>().having(
          (s) => s.isFromCache,
          'isFromCache',
          isTrue,
        ),
      ],
    );

    blocTest<CoursesBloc, CoursesState>(
      'sans cache → comportement normal (spinner → loaded)',
      build: () {
        when(() => repository.cachedCourses()).thenAnswer((_) async => null);
        when(
          () =>
              repository.fetchMyCourses(page: 1, search: any(named: 'search')),
        ).thenAnswer((_) async => const Success([math]));
        return CoursesBloc(repository: repository);
      },
      act: (bloc) => bloc.add(const CoursesStarted()),
      expect: () => [
        const CoursesLoading(),
        const CoursesLoaded(courses: [math]),
      ],
    );
  });
}
