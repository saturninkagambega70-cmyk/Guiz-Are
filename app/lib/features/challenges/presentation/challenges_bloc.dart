import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failure.dart';
import '../domain/challenge.dart';

abstract interface class ChallengeRepository {
  Future<Result<List<Challenge>>> fetchByCourse(String courseId);
  Future<Result<Challenge>> getById(String challengeId);
  Future<Result<RunResult>> runChallenge(String challengeId, List<ChallengeFile> files);
  Future<Result<Challenge>> create({
    required String courseId,
    required String title,
    required String description,
    required String section,
    required String language,
    required List<Map<String, dynamic>> files,
    required List<Map<String, dynamic>> tests,
  });
}

// Events
sealed class ChallengesEvent extends Equatable {
  const ChallengesEvent();
  @override
  List<Object?> get props => [];
}

class ChallengesStarted extends ChallengesEvent {
  const ChallengesStarted(this.courseId);
  final String courseId;
  @override
  List<Object?> get props => [courseId];
}

class ChallengesRefreshed extends ChallengesEvent {
  const ChallengesRefreshed();
}

// States
sealed class ChallengesState extends Equatable {
  const ChallengesState();
  @override
  List<Object?> get props => [];
}

class ChallengesLoading extends ChallengesState {
  const ChallengesLoading();
}

class ChallengesError extends ChallengesState {
  const ChallengesError(this.failure);
  final Failure failure;
  @override
  List<Object?> get props => [failure];
}

class ChallengesEmpty extends ChallengesState {
  const ChallengesEmpty();
}

class ChallengesLoaded extends ChallengesState {
  const ChallengesLoaded({required this.courseId, required this.challenges});
  final String courseId;
  final List<Challenge> challenges;
  @override
  List<Object?> get props => [courseId, challenges];
}

class ChallengesBloc extends Bloc<ChallengesEvent, ChallengesState> {
  ChallengesBloc({required this.repository}) : super(const ChallengesLoading()) {
    on<ChallengesStarted>(_onStarted);
    on<ChallengesRefreshed>(_onRefreshed);
  }

  final ChallengeRepository repository;
  String? _courseId;

  Future<void> _onStarted(ChallengesStarted event, Emitter<ChallengesState> emit) async {
    _courseId = event.courseId;
    emit(const ChallengesLoading());
    await _load(emit, event.courseId);
  }

  Future<void> _onRefreshed(ChallengesRefreshed event, Emitter<ChallengesState> emit) async {
    final courseId = _courseId;
    if (courseId == null) return;
    await _load(emit, courseId);
  }

  Future<void> _load(Emitter<ChallengesState> emit, String courseId) async {
    final result = await repository.fetchByCourse(courseId);
    result.fold(
      (failure) => emit(ChallengesError(failure)),
      (challenges) => emit(
        challenges.isEmpty
            ? const ChallengesEmpty()
            : ChallengesLoaded(courseId: courseId, challenges: challenges),
      ),
    );
  }
}
