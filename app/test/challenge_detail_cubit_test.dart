import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quizarena/core/error/failure.dart';
import 'package:quizarena/features/challenges/domain/challenge.dart';
import 'package:quizarena/features/challenges/presentation/challenge_detail_cubit.dart';
import 'package:quizarena/features/challenges/presentation/challenges_bloc.dart';

class _FakeRepo implements ChallengeRepository {
  _FakeRepo({this.challenge, this.list = const [], this.failure});

  Challenge? challenge;
  List<Challenge> list;
  Failure? failure;

  @override
  Future<Result<List<Challenge>>> fetchByCourse(String courseId) async => Success(list);

  @override
  Future<Result<Challenge>> getById(String id) async => failure != null ? Err(failure!) : Success(challenge!);

  @override
  Future<Result<RunResult>> runChallenge(String id, List<ChallengeFile> files) async =>
      failure != null ? Err(failure!) : Success(RunResult(status: 'passed', results: const [], stdout: '', stderr: ''));

  @override
  Future<Result<Challenge>> create({
    required String courseId,
    required String title,
    required String description,
    required String section,
    required String language,
    required List<Map<String, dynamic>> files,
    required List<Map<String, dynamic>> tests,
  }) async => throw UnimplementedError();
}

Challenge _challenge({bool completed = false}) => Challenge(
      id: 'c1',
      courseId: 'course1',
      title: 'Add',
      description: 'desc',
      section: 'Part 1',
      language: ChallengeLanguage.js,
      files: const [ChallengeFile(name: 'main.js', content: 'code', editable: true)],
      tests: const [ChallengeTestCase(id: 't1', text: 'works', code: 'assert(true)')],
      status: 'published',
      completed: completed,
    );

void main() {
  group('ChallengeDetailCubit', () {
    blocTest<ChallengeDetailCubit, ChallengeDetailState>(
      'loads challenge and computes next/prev',
      build: () => ChallengeDetailCubit(
        repository: _FakeRepo(
          challenge: _challenge(),
          list: [_challenge(), _challenge().copyWith(files: const [])],
        ),
      ),
      act: (c) => c.load('c1'),
      expect: () => [
        isA<ChallengeDetailLoading>(),
        isA<ChallengeDetailLoaded>().having((s) => s.challenge.id, 'id', 'c1'),
      ],
    );

    blocTest<ChallengeDetailCubit, ChallengeDetailState>(
      'emits error on load failure',
      build: () => ChallengeDetailCubit(
        repository: _FakeRepo(failure: const Failure(type: FailureType.server, message: 'nope')),
      ),
      act: (c) => c.load('c1'),
      expect: () => [isA<ChallengeDetailLoading>(), isA<ChallengeDetailError>()],
    );
  });
}
