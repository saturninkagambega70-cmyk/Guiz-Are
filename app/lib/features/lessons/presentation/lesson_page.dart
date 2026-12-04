import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../data/lesson_repository.dart';
import '../domain/lesson.dart';

class LessonPage extends StatefulWidget {
  const LessonPage({super.key, required this.lessonId});
  final String lessonId;
  @override
  State<LessonPage> createState() => _LessonPageState();
}

class _LessonPageState extends State<LessonPage> {
  late Future<Lesson?> _future;
  bool _completing = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Lesson?> _load() async {
    final res = await getIt<LessonRepository>().getById(widget.lessonId);
    return res.fold((_) => null, (l) => l);
  }

  Future<void> _complete(Lesson lesson) async {
    setState(() => _completing = true);
    final res = await getIt<LessonRepository>().complete(lesson.id);
    if (!mounted) return;
    setState(() => _completing = false);
    res.fold(
      (f) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(f.message))),
      (_) => setState(() => _future = _load()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthBloc>().state;
    final isStudent = auth is AuthStateAuthenticated && !auth.user.isTeacher;
    return Scaffold(
      appBar: AppBar(title: const Text('Lesson')),
      body: FutureBuilder<Lesson?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final lesson = snap.data;
          if (lesson == null) return const Center(child: Text('Lesson not found'));
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(lesson.section, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Text(lesson.title, style: Theme.of(context).textTheme.headlineMedium),
              if (lesson.completed) ...[
                const SizedBox(height: 8),
                const Chip(avatar: Icon(Icons.check_circle, size: 18), label: Text('Completed')),
              ],
              const SizedBox(height: 16),
              SelectableText(lesson.content.isEmpty ? 'No content yet.' : lesson.content, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 24),
              if (isStudent && !lesson.completed)
                FilledButton.icon(
                  onPressed: _completing ? null : () => _complete(lesson),
                  icon: const Icon(Icons.check),
                  label: Text(_completing ? 'Saving...' : 'Mark as complete'),
                ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: () => context.pop(), child: const Text('Back')),
            ],
          );
        },
      ),
    );
  }
}
