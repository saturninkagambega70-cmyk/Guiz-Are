import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failure.dart';
import '../../auth/data/error_mapper.dart';
import 'certificate_download.dart';

class CertificateInfo extends Equatable {
  const CertificateInfo({
    required this.id,
    required this.verificationCode,
    required this.issuedAt,
    required this.passedQuizzes,
    required this.totalQuizzes,
    required this.averageScore,
  });

  final String id;
  final String verificationCode;
  final DateTime issuedAt;
  final int passedQuizzes;
  final int totalQuizzes;
  final int averageScore;

  factory CertificateInfo.fromJson(Map<String, dynamic> json) => CertificateInfo(
        id: json['id'] as String? ?? '',
        verificationCode: json['verificationCode'] as String? ?? '',
        issuedAt: DateTime.tryParse(json['issuedAt'] as String? ?? '') ?? DateTime.now(),
        passedQuizzes: (json['passedQuizzes'] as num?)?.toInt() ?? 0,
        totalQuizzes: (json['totalQuizzes'] as num?)?.toInt() ?? 0,
        averageScore: (json['averageScore'] as num?)?.toInt() ?? 0,
      );

  @override
  List<Object?> get props => [id, verificationCode, issuedAt, passedQuizzes, totalQuizzes, averageScore];
}

class CertificateEligibility extends Equatable {
  const CertificateEligibility({
    required this.eligible,
    required this.passThreshold,
    required this.totalQuizzes,
    required this.passedQuizzes,
    required this.averageScore,
    required this.missingQuizIds,
    this.certificate,
  });

  final bool eligible;
  final int passThreshold;
  final int totalQuizzes;
  final int passedQuizzes;
  final int averageScore;
  final List<String> missingQuizIds;
  final CertificateInfo? certificate;

  factory CertificateEligibility.fromJson(Map<String, dynamic> json) => CertificateEligibility(
        eligible: json['eligible'] as bool? ?? false,
        passThreshold: (json['passThreshold'] as num?)?.toInt() ?? 70,
        totalQuizzes: (json['totalQuizzes'] as num?)?.toInt() ?? 0,
        passedQuizzes: (json['passedQuizzes'] as num?)?.toInt() ?? 0,
        averageScore: (json['averageScore'] as num?)?.toInt() ?? 0,
        missingQuizIds: (json['missingQuizIds'] as List<dynamic>? ?? const []).cast<String>(),
        certificate: json['certificate'] is Map<String, dynamic>
            ? CertificateInfo.fromJson(json['certificate'] as Map<String, dynamic>)
            : null,
      );

  @override
  List<Object?> get props => [eligible, passThreshold, totalQuizzes, passedQuizzes, averageScore, missingQuizIds, certificate];
}

abstract interface class CertificateRepository {
  Future<Result<CertificateEligibility>> eligibility(String courseId);
  Future<Result<CertificateInfo>> issue(String courseId);
  Future<Result<List<int>>> download(String courseId);
}

class DioCertificateRepository implements CertificateRepository {
  DioCertificateRepository({required this.dio});
  final Dio dio;

  @override
  Future<Result<CertificateEligibility>> eligibility(String courseId) async {
    try {
      final res = await dio.get<dynamic>('/certificates/course/$courseId/eligibility');
      return Success(CertificateEligibility.fromJson(res.data as Map<String, dynamic>));
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<CertificateInfo>> issue(String courseId) async {
    try {
      final res = await dio.post<dynamic>('/certificates/course/$courseId/issue');
      final body = res.data as Map<String, dynamic>;
      return Success(CertificateInfo.fromJson(body['certificate'] as Map<String, dynamic>));
    } catch (e) {
      return Err(mapDioError(e));
    }
  }

  @override
  Future<Result<List<int>>> download(String courseId) async {
    try {
      final res = await dio.get<List<int>>(
        '/certificates/course/$courseId/download',
        options: Options(responseType: ResponseType.bytes),
      );
      return Success(res.data ?? const []);
    } catch (e) {
      return Err(mapDioError(e));
    }
  }
}

sealed class CertificateState extends Equatable {
  const CertificateState();
  @override
  List<Object?> get props => [];
}

class CertificateLoading extends CertificateState {
  const CertificateLoading();
}

class CertificateError extends CertificateState {
  const CertificateError(this.message);
  final String message;
  @override
  List<Object?> get props => [message];
}

class CertificateLoaded extends CertificateState {
  const CertificateLoaded({required this.eligibility, this.claiming = false, this.downloading = false, this.message});
  final CertificateEligibility eligibility;
  final bool claiming;
  final bool downloading;
  final String? message;

  CertificateLoaded copyWith({CertificateEligibility? eligibility, bool? claiming, bool? downloading, String? message, bool clearMessage = false}) {
    return CertificateLoaded(
      eligibility: eligibility ?? this.eligibility,
      claiming: claiming ?? this.claiming,
      downloading: downloading ?? this.downloading,
      message: clearMessage ? null : (message ?? this.message),
    );
  }

  @override
  List<Object?> get props => [eligibility, claiming, downloading, message];
}

class CertificateCubit extends Cubit<CertificateState> {
  CertificateCubit({required this.repository, required this.courseId}) : super(const CertificateLoading());

  final CertificateRepository repository;
  final String courseId;

  Future<void> load() async {
    emit(const CertificateLoading());
    final result = await repository.eligibility(courseId);
    result.fold(
      (f) => emit(CertificateError(f.message)),
      (e) => emit(CertificateLoaded(eligibility: e)),
    );
  }

  Future<void> claim() async {
    final current = state;
    if (current is! CertificateLoaded || current.claiming) return;
    emit(current.copyWith(claiming: true, clearMessage: true));
    final result = await repository.issue(courseId);
    final latest = state;
    if (latest is! CertificateLoaded) return;
    await result.fold(
      (f) async => emit(latest.copyWith(claiming: false, message: f.message)),
      (cert) async {
        final refreshed = await repository.eligibility(courseId);
        refreshed.fold(
          (f) => emit(latest.copyWith(claiming: false, message: f.message)),
          (e) => emit(CertificateLoaded(eligibility: e, message: 'Certificate claimed!')),
        );
      },
    );
  }

  Future<void> download() async {
    final current = state;
    if (current is! CertificateLoaded || current.downloading) return;
    emit(current.copyWith(downloading: true, clearMessage: true));
    final result = await repository.download(courseId);
    final latest = state;
    if (latest is! CertificateLoaded) return;
    await result.fold(
      (f) async => emit(latest.copyWith(downloading: false, message: f.message)),
      (bytes) async {
        await saveCertificateBytes(bytes, 'certificate-$courseId.pdf');
        emit(latest.copyWith(downloading: false, message: 'Certificate downloaded.'));
      },
    );
  }
}
