import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failure.dart';
import '../domain/challenge.dart';
import 'challenges_bloc.dart';

sealed class ChallengeDetailState extends Equatable {
  const ChallengeDetailState();
  @override
  List<Object?> get props => [];
}

class ChallengeDetailLoading extends ChallengeDetailState {
  const ChallengeDetailLoading();
}

class ChallengeDetailError extends ChallengeDetailState {
  const ChallengeDetailError(this.failure);
  final Failure failure;
  @override
  List<Object?> get props => [failure];
}

class ChallengeDetailLoaded extends ChallengeDetailState {
  const ChallengeDetailLoaded({
    required this.challenge,
    required this.files,
    this.running = false,
    this.runResult,
    this.runFailure,
    this.nextChallengeId,
    this.prevChallengeId,
  });

  final Challenge challenge;
  final List<ChallengeFile> files;
  final bool running;
  final RunResult? runResult;
  final Failure? runFailure;
  final String? nextChallengeId;
  final String? prevChallengeId;

  ChallengeDetailLoaded copyWith({
    Challenge? challenge,
    List<ChallengeFile>? files,
    bool? running,
    RunResult? runResult,
    Failure? runFailure,
    String? nextChallengeId,
    String? prevChallengeId,
    bool clearRunResult = false,
    bool clearRunFailure = false,
  }) {
    return ChallengeDetailLoaded(
      challenge: challenge ?? this.challenge,
      files: files ?? this.files,
      running: running ?? this.running,
      runResult: clearRunResult ? null : (runResult ?? this.runResult),
      runFailure: clearRunFailure ? null : (runFailure ?? this.runFailure),
      nextChallengeId: nextChallengeId ?? this.nextChallengeId,
      prevChallengeId: prevChallengeId ?? this.prevChallengeId,
    );
  }

  @override
  List<Object?> get props => [challenge, files, running, runResult, runFailure, nextChallengeId, prevChallengeId];
}

class ChallengeDetailCubit extends Cubit<ChallengeDetailState> {
  ChallengeDetailCubit({required this.repository}) : super(const ChallengeDetailLoading());

  final ChallengeRepository repository;

  Future<void> load(String challengeId) async {
    emit(const ChallengeDetailLoading());
    try {
      final result = await repository.getById(challengeId);
      await result.fold(
        (failure) async => emit(ChallengeDetailError(failure)),
        (challenge) async {
          String? nextId;
          String? prevId;
          final listResult = await repository.fetchByCourse(challenge.courseId);
          listResult.fold((_) {}, (items) {
            final idx = items.indexWhere((c) => c.id == challenge.id);
            if (idx > 0) prevId = items[idx - 1].id;
            if (idx >= 0 && idx < items.length - 1) nextId = items[idx + 1].id;
          });
          emit(ChallengeDetailLoaded(
            challenge: challenge,
            files: challenge.files.map((f) => f.copyWith()).toList(),
            nextChallengeId: nextId,
            prevChallengeId: prevId,
          ));
        },
      );
    } catch (e) {
      emit(ChallengeDetailError(Failure(type: FailureType.local, message: e.toString())));
    }
  }

  void updateFile(String name, String content) {
    final current = state;
    if (current is! ChallengeDetailLoaded) return;
    final files = current.files
        .map((f) => f.name == name ? f.copyWith(content: content) : f)
        .toList();
    emit(current.copyWith(files: files, clearRunResult: true, clearRunFailure: true));
  }

  Future<void> run() async {
    final current = state;
    if (current is! ChallengeDetailLoaded || current.running) return;
    emit(current.copyWith(running: true, clearRunFailure: true));
    final result = await repository.runChallenge(current.challenge.id, current.files);
    final latest = state;
    if (latest is! ChallengeDetailLoaded) return;
    result.fold(
      (failure) => emit(latest.copyWith(running: false, runFailure: failure)),
      (runResult) => emit(latest.copyWith(
        running: false,
        runResult: runResult,
        challenge: runResult.allPassed ? latest.challenge.copyWith(completed: true) : latest.challenge,
      )),
    );
  }
}
