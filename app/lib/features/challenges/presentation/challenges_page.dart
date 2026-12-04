import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../domain/challenge.dart';
import 'challenges_bloc.dart';

class ChallengesPage extends StatelessWidget {
  const ChallengesPage({super.key, required this.courseId});

  final String courseId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ChallengesBloc(repository: getIt<ChallengeRepository>())
        ..add(ChallengesStarted(courseId)),
      child: _ChallengesView(courseId: courseId),
    );
  }
}

class _ChallengesView extends StatelessWidget {
  const _ChallengesView({required this.courseId});

  final String courseId;

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthBloc>().state;
    final isTeacher = auth is AuthStateAuthenticated && auth.user.isTeacher;
    return Scaffold(
      appBar: AppBar(title: const Text('Challenges')),
      floatingActionButton: isTeacher
          ? FloatingActionButton.extended(
              onPressed: () async {
                await context.push('/courses/$courseId/challenges/new');
                if (context.mounted) context.read<ChallengesBloc>().add(const ChallengesRefreshed());
              },
              icon: const Icon(Icons.add),
              label: const Text('Create'),
            )
          : null,
      body: BlocBuilder<ChallengesBloc, ChallengesState>(
        builder: (context, state) {
          return switch (state) {
            ChallengesLoading() => const Center(child: CircularProgressIndicator()),
            ChallengesError(:final failure) => _ErrorView(
                message: failure.message,
                onRetry: () => context.read<ChallengesBloc>().add(const ChallengesRefreshed()),
              ),
            ChallengesEmpty() => const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No coding challenges yet.\nYour teacher can add HTML, CSS, JS or Python challenges.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ChallengesLoaded(:final challenges, :final courseId) => _ChallengeList(
                courseId: courseId,
                challenges: challenges,
              ),
          };
        },
      ),
    );
  }
}

class _ChallengeList extends StatelessWidget {
  const _ChallengeList({required this.courseId, required this.challenges});

  final String courseId;
  final List<Challenge> challenges;

  IconData _icon(ChallengeLanguage lang) => switch (lang) {
        ChallengeLanguage.html => Icons.code,
        ChallengeLanguage.css => Icons.palette_outlined,
        ChallengeLanguage.js => Icons.javascript,
        ChallengeLanguage.python => Icons.terminal,
      };

  String _label(ChallengeLanguage lang) => switch (lang) {
        ChallengeLanguage.html => 'HTML',
        ChallengeLanguage.css => 'CSS',
        ChallengeLanguage.js => 'JavaScript',
        ChallengeLanguage.python => 'Python',
      };

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: challenges.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final c = challenges[index];
        return Card(
          child: ListTile(
            leading: Icon(
              c.completed ? Icons.check_circle : _icon(c.language),
              size: 32,
            ),
            title: Text(c.title),
            subtitle: Text('${_label(c.language)} · ${c.tests.length} test(s)${c.completed ? ' · completed' : ''}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await context.push('/courses/$courseId/challenges/${c.id}');
              if (context.mounted) {
                context.read<ChallengesBloc>().add(const ChallengesRefreshed());
              }
            },
          ),
        );
      },
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
