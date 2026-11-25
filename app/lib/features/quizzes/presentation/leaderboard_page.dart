/// Écran Leaderboard (C6) — classement d'un quiz (meilleur essai par étudiant).
///
/// Affiche le titre du quiz + la table du serveur :
/// `GET /quizzes/:id/leaderboard` → `{ quizId, title, entries: [{rank, ...}] }`.
///
/// Designé pour être lu en démo : stdérie sur l'écran d'un quiz.
library;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'quizzes_bloc.dart';

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key, required this.quizId});

  final String quizId;

  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  @override
  void initState() {
    super.initState();
    context.read<QuizzesBloc>().add(QuizLeaderboardRequested(widget.quizId));
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<QuizzesBloc, QuizzesState>(
      builder: (context, state) {
        return switch (state) {
          LeaderboardLoading() => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          LeaderboardError(:final failure) => Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 64),
                    const SizedBox(height: 12),
                    Text(failure.message, textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          ),
          LeaderboardEmpty() => const Scaffold(
            body: Center(child: Text('No results yet — take a quiz first!')),
          ),
          LeaderboardLoaded(:final summary) => _ListView(summary: summary),
          _ => const SizedBox.shrink(),
        };
      },
    );
  }
}

class _ListView extends StatelessWidget {
  const _ListView({required this.summary});

  final LeaderboardSummary summary;

  String _score(LeaderboardEntry e) => '${e.score}/${e.maxScore}';

  String _display(LeaderboardEntry e) =>
      e.displayName ??
      'Student ${e.studentId.substring(e.studentId.length - 6)}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(summary.quizTitle)),
      body: ListView.builder(
        itemCount: summary.entries.length,
        itemBuilder: (context, index) {
          final entry = summary.entries[index];
          final icon = index == 0
              ? const Icon(Icons.star, color: Colors.amber)
              : index == 1
              ? const Icon(Icons.star_half, color: Colors.grey)
              : const Icon(Icons.star_border, color: Colors.grey);
          return ListTile(
            leading: Column(
              mainAxisSize: MainAxisSize.min,
              children: [icon, Text('${entry.rank}')],
            ),
            title: Text(_display(entry)),
            subtitle: Text('${entry.attempts} attempt(s) — ${_score(entry)}'),
            trailing: Text(
              _score(entry),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          );
        },
      ),
    );
  }
}
