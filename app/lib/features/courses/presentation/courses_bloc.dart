/// Liste des cours (C2 côté étudiant : mes cours ; côté teacher : mes cours créés).
///
/// F7 — les quatre états sont distincts et tous atteignables :
///   loading (spinner), empty (message + action), error (message + RETRY), content (liste).
library;

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rxdart/rxdart.dart';

import '../../../core/error/failure.dart';

// ------------------------------------------------------------------ Entité

class Course extends Equatable {
  const Course({
    required this.id,
    required this.code,
    required this.name,
    required this.description,
    required this.studentCount,
  });

  final String id;
  final String code;
  final String name;
  final String description;
  final int studentCount;

  factory Course.fromJson(Map<String, dynamic> json) => Course(
    id: json['id'] as String,
    code: json['code'] as String? ?? '',
    name: json['name'] as String? ?? '',
    description: json['description'] as String? ?? '',
    studentCount: (json['studentCount'] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'code': code,
    'name': name,
    'description': description,
    'studentCount': studentCount,
  };

  @override
  List<Object?> get props => [id, code, name, description, studentCount];
}

// ------------------------------------------------------------------ Repository

abstract interface class CourseRepository {
  Future<Result<List<Course>>> fetchMyCourses({int page = 1, String? search});

  /// F9 — cache local de la dernière liste connue (démarrage offline).
  /// `null` = jamais chargé. Ne JETTE jamais une Failure : le cache est
  /// optionnel, son absence n'est pas une erreur.
  Future<List<Course>?> cachedCourses();

  /// C2 — rejoindre avec un code à 6 caractères.
  Future<Result<Course>> joinByCode(String code);

  Future<Result<Course>> createCourse({
    required String name,
    required String? description,
  });

  Future<Result<Course>> getById(String courseId);
}

// ------------------------------------------------------------------ Events

sealed class CoursesEvent extends Equatable {
  const CoursesEvent();
  @override
  List<Object?> get props => [];
}

class CoursesStarted extends CoursesEvent {
  const CoursesStarted();
}

class CoursesRefreshed extends CoursesEvent {
  const CoursesRefreshed();
}

/// Recherche debouncée — le transformer d'événement est branché sur cet event (F8).
class CoursesSearchChanged extends CoursesEvent {
  const CoursesSearchChanged(this.query);
  final String query;
  @override
  List<Object?> get props => [query];
}

class CoursesJoinRequested extends CoursesEvent {
  const CoursesJoinRequested(this.code);
  final String code;
  @override
  List<Object?> get props => [code];
}

// ------------------------------------------------------------------ States

sealed class CoursesState extends Equatable {
  const CoursesState();
  @override
  List<Object?> get props => [];
}

/// Chargement initial (F7).
class CoursesLoading extends CoursesState {
  const CoursesLoading();
}

/// Chargé mais vide (F7) — distinct de l'erreur.
class CoursesEmpty extends CoursesState {
  const CoursesEmpty({this.message = 'No courses yet'});
  final String message;
  @override
  List<Object?> get props => [message];
}

/// Échec + retry (F7).
class CoursesError extends CoursesState {
  const CoursesError(this.failure);
  final Failure failure;
  @override
  List<Object?> get props => [failure];
}

class CoursesLoaded extends CoursesState {
  const CoursesLoaded({
    required this.courses,
    this.searchQuery = '',
    this.isJoining = false,
    this.joinFailure,
    this.joinSuccess = false,
    this.isFromCache = false,
  });

  final List<Course> courses;
  final String searchQuery;
  final bool isJoining;
  final Failure? joinFailure;

  /// True juste après un join réussi, pour fermer la bottom sheet (optimiste géré ci-dessous).
  final bool joinSuccess;

  /// F9 — true quand on affiche la copie locale du cache.
  final bool isFromCache;

  CoursesLoaded copyWith({
    List<Course>? courses,
    String? searchQuery,
    bool? isJoining,
    Failure? joinFailure,
    bool? joinSuccess,
    bool? isFromCache,
  }) => CoursesLoaded(
    courses: courses ?? this.courses,
    searchQuery: searchQuery ?? this.searchQuery,
    isJoining: isJoining ?? this.isJoining,
    joinFailure: joinFailure,
    joinSuccess: joinSuccess ?? this.joinSuccess,
    isFromCache: isFromCache ?? this.isFromCache,
  );

  @override
  List<Object?> get props => [
    courses,
    searchQuery,
    isJoining,
    joinFailure,
    joinSuccess,
    isFromCache,
  ];
}

// ------------------------------------------------------------------ Bloc

class CoursesBloc extends Bloc<CoursesEvent, CoursesState> {
  CoursesBloc({required this.repository}) : super(const CoursesLoading()) {
    on<CoursesStarted>(_onStarted);
    on<CoursesRefreshed>(_onRefreshed);

    // F8 — transformer volontaire : le debounce (300 ms) du champ de recherche.
    // Sans lui, on enverrait une requête par frappe ; avec lui, seule la dernière
    // saisie stabilisée déclenche un appel réseau.
    on<CoursesSearchChanged>(
      _onSearchChanged,
      transformer: restartableDebounce(const Duration(milliseconds: 300)),
    );

    on<CoursesJoinRequested>(_onJoin);
  }

  final CourseRepository repository;

  /// F9 — cache puis network : on affiche la copie locale S'IL faut (plus
  /// rapide, plus fiiable offline), puis le réseau confirme ou rafraîchit.
  /// En échec réseau, on GARDE le cache.
  Future<void> _onStarted(
    CoursesStarted event,
    Emitter<CoursesState> emit,
  ) async {
    final cached = await repository.cachedCourses();

    if (cached != null && cached.isNotEmpty) {
      // 1. Affichage immédiat depuis le cache (pas de spinner).
      emit(CoursesLoaded(courses: cached, isFromCache: true));

      // 2. Puis le réseau : échec → on GARDE le cache ; succès → la vérité.
      final result = await repository.fetchMyCourses(search: '');
      result.fold(
        (_) => emit(CoursesLoaded(courses: cached, isFromCache: true)),
        (fresh) => emit(
          fresh.isEmpty ? const CoursesEmpty() : CoursesLoaded(courses: fresh),
        ),
      );
      return;
    }

    // Rien en cache : comportement normal (spinner → loaded/empty/error).
    emit(const CoursesLoading());
    await _load(emit, query: '');
  }

  Future<void> _onRefreshed(
    CoursesRefreshed event,
    Emitter<CoursesState> emit,
  ) async {
    final query = state is CoursesLoaded
        ? (state as CoursesLoaded).searchQuery
        : '';
    await _load(emit, query: query);
  }

  Future<void> _onSearchChanged(
    CoursesSearchChanged event,
    Emitter<CoursesState> emit,
  ) async {
    await _load(emit, query: event.query);
  }

  Future<void> _load(
    Emitter<CoursesState> emit, {
    required String query,
  }) async {
    final result = await repository.fetchMyCourses(
      search: query.isEmpty ? null : query,
    );
    result.fold((failure) => emit(CoursesError(failure)), (courses) {
      if (courses.isEmpty && query.isEmpty) {
        emit(const CoursesEmpty());
      } else {
        emit(CoursesLoaded(courses: courses, searchQuery: query));
      }
    });
  }

  /// Join optimiste (F8) : on ajoute un cours fantôme immédiatement, puis on
  /// remplace par la vraie réponse. En échec, on ROLLBACK à l'état précédent.
  Future<void> _onJoin(
    CoursesJoinRequested event,
    Emitter<CoursesState> emit,
  ) async {
    final previous = state;
    final current = state is CoursesLoaded ? state as CoursesLoaded : null;

    // 1. Mise à jour optimiste : le cours apparaît tout de suite.
    emit(
      current?.copyWith(
            isJoining: true,
            joinFailure: null,
            joinSuccess: false,
          ) ??
          CoursesLoaded(courses: const [], isJoining: true),
    );

    final result = await repository.joinByCode(event.code.trim().toUpperCase());

    result.fold(
      // 2. ROLLBACK : on revient à l'état d'avant, avec l'erreur affichée.
      (failure) {
        if (previous is CoursesLoaded ||
            previous is CoursesEmpty ||
            previous is CoursesError) {
          emit(
            previous is CoursesLoaded
                ? previous.copyWith(isJoining: false, joinFailure: failure)
                : previous,
          );
          if (previous is! CoursesLoaded) {
            emit(CoursesLoaded(courses: const [], joinFailure: failure));
          }
        }
      },
      (course) {
        if (current != null) {
          // 3. Succès : on remplace le fantôme par le cours réel (avec son vrai code).
          final updated = List<Course>.from(current.courses);
          final idx = updated.indexWhere((c) => c.id == course.id);
          if (idx >= 0) {
            updated[idx] = course;
          } else if (!updated.any((c) => c.id == course.id)) {
            updated.insert(0, course);
          }
          emit(
            current.copyWith(
              courses: updated,
              isJoining: false,
              joinFailure: null,
              joinSuccess: true,
            ),
          );
        } else {
          emit(CoursesLoaded(courses: [course], joinSuccess: true));
        }
      },
    );
  }
}

/// Transformer d'événement "restartable + debounce" (F8).
///
/// - `debounceTime` : on attend `delay` de silence avant de traiter → une requête
///   au lieu d'une par frappe dans le champ de recherche ;
/// - `switchMap` : si un nouvel event arrive pendant le délai (ou pendant la requête
///   en cours), l'abandoned est abandonnée au profit de la plus récente — jamais
///   de réponse périmée qui écrase une réponse fraîche.
EventTransformer<E> restartableDebounce<E>(Duration delay) =>
    (events, mapper) => events.debounceTime(delay).switchMap(mapper);
