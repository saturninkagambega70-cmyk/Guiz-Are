import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import 'certificate_cubit.dart';

class CertificateCard extends StatelessWidget {
  const CertificateCard({super.key, required this.courseId});

  final String courseId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => CertificateCubit(
        repository: DioCertificateRepository(dio: getIt<Dio>()),
        courseId: courseId,
      )..load(),
      child: const _CertificateCardView(),
    );
  }
}

class _CertificateCardView extends StatelessWidget {
  const _CertificateCardView();

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CertificateCubit, CertificateState>(
      listener: (context, state) {
        if (state is CertificateLoaded && state.message != null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(state.message!)));
        }
      },
      builder: (context, state) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: switch (state) {
              CertificateLoading() => const Row(
                  children: [
                    SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 12),
                    Text('Checking certificate eligibility...'),
                  ],
                ),
              CertificateError(:final message) => Row(
                  children: [
                    const Icon(Icons.error_outline),
                    const SizedBox(width: 12),
                    Expanded(child: Text(message)),
                    TextButton(
                      onPressed: () => context.read<CertificateCubit>().load(),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              CertificateLoaded(:final eligibility) => _Loaded(eligibility: eligibility, claiming: state.claiming, downloading: state.downloading),
            },
          ),
        );
      },
    );
  }
}

class _Loaded extends StatelessWidget {
  const _Loaded({required this.eligibility, required this.claiming, required this.downloading});

  final CertificateEligibility eligibility;
  final bool claiming;
  final bool downloading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cert = eligibility.certificate;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Course certificate', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(
          '${eligibility.passedQuizzes}/${eligibility.totalQuizzes} quizzes passed · threshold ${eligibility.passThreshold}% · average ${eligibility.averageScore}%',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        if (cert != null) ...[
          Text('Verification code: ${cert.verificationCode}', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: downloading ? null : () => context.read<CertificateCubit>().download(),
            icon: downloading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download),
            label: Text(downloading ? 'Downloading...' : 'Download certificate'),
          ),
        ] else if (eligibility.eligible) ...[
          Text('You completed all required quizzes. You can claim your certificate.', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: claiming ? null : () => context.read<CertificateCubit>().claim(),
            icon: claiming
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.workspace_premium),
            label: Text(claiming ? 'Claiming...' : 'Claim certificate'),
          ),
        ] else ...[
          Text(
            eligibility.totalQuizzes == 0
                ? 'No published quizzes yet. Complete all required quizzes to earn a certificate.'
                : 'Pass all published quizzes to earn your certificate.',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ],
    );
  }
}
