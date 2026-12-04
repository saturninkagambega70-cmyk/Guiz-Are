import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quizarena/core/error/failure.dart';
import 'package:quizarena/features/certificates/presentation/certificate_cubit.dart';

class _FakeCertRepo implements CertificateRepository {
  _FakeCertRepo({required this.eligibilityValue});
  CertificateEligibility eligibilityValue;

  @override
  Future<Result<CertificateEligibility>> eligibility(String courseId) async => Success(eligibilityValue);

  @override
  Future<Result<CertificateInfo>> issue(String courseId) async => Success(CertificateInfo(
        id: 'cert1',
        verificationCode: 'ABC123',
        issuedAt: DateTime(2026, 1, 1),
        passedQuizzes: 2,
        totalQuizzes: 2,
        averageScore: 90,
      ));

  @override
  Future<Result<List<int>>> download(String courseId) async => const Success([1, 2, 3]);
}

void main() {
  final eligible = CertificateEligibility(
    eligible: true,
    passThreshold: 70,
    totalQuizzes: 2,
    passedQuizzes: 2,
    averageScore: 90,
    missingQuizIds: const [],
  );

  blocTest<CertificateCubit, CertificateState>(
    'loads eligibility',
    build: () => CertificateCubit(repository: _FakeCertRepo(eligibilityValue: eligible), courseId: 'c1'),
    act: (c) => c.load(),
    expect: () => [isA<CertificateLoading>(), isA<CertificateLoaded>().having((s) => s.eligibility.eligible, 'eligible', true)],
  );
}
