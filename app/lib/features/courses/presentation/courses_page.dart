/// Écran « Mes cours » — F7 (loading/empty/error/content), F8 (join optimiste),
/// C2 (rejoindre un cours par code).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/failure.dart';
import '../../auth/presentation/auth_bloc.dart';
import 'courses_bloc.dart';

class CoursesPage extends StatefulWidget {
  const CoursesPage({super.key});

  @override
  State<CoursesPage> createState() => _CoursesPageState();
}

class _CoursesPageState extends State<CoursesPage> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    context.read<CoursesBloc>().add(const CoursesStarted());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openJoinSheet() async {
    final controller = TextEditingController();
    final bloc = context.read<CoursesBloc>();
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Join a course',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Course code',
                hintText: 'e.g. MWD4XK',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(sheetContext).pop(controller.text),
              child: const Text('Join'),
            ),
          ],
        ),
      ),
    );
    if (result != null && result.trim().isNotEmpty) {
      bloc.add(CoursesJoinRequested(result.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My courses'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Sign out',
            // Déconnecte via l'AuthBloc : le routeur (F5) reverra
            // AuthStateUnauthenticated et redirigera vers /login.
            onPressed: () =>
                context.read<AuthBloc>().add(const AuthLogoutRequested()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openJoinSheet,
        icon: const Icon(Icons.add),
        label: const Text('Join'),
      ),
      body: BlocConsumer<CoursesBloc, CoursesState>(
        listener: (context, state) {
          if (state is CoursesLoaded && state.joinSuccess) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Joined the course!')));
          }
          if (state is CoursesLoaded && state.joinFailure != null) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(state.joinFailure!.message)));
          }
        },
        builder: (context, state) {
          return switch (state) {
            CoursesLoading() => const Center(
              child: CircularProgressIndicator(),
            ),
            CoursesError(:final failure) => _ErrorView(
              failure: failure,
              onRetry: () =>
                  context.read<CoursesBloc>().add(const CoursesStarted()),
            ),
            CoursesEmpty() => _EmptyView(onJoin: _openJoinSheet),
            CoursesLoaded(:final courses) => _ListView(
              courses: courses,
              search: _search,
              isJoining: state.isJoining,
              onChanged: (q) =>
                  context.read<CoursesBloc>().add(CoursesSearchChanged(q)),
            ),
          };
        },
      ),
    );
  }
}

class _ListView extends StatelessWidget {
  const _ListView({
    required this.courses,
    required this.search,
    required this.isJoining,
    required this.onChanged,
  });

  final List<Course> courses;
  final TextEditingController search;
  final bool isJoining;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: search,
            onChanged: onChanged,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Search courses',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        if (isJoining) const LinearProgressIndicator(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async =>
                context.read<CoursesBloc>().add(const CoursesRefreshed()),
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: courses.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final course = courses[index];
                return ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      course.name.isNotEmpty
                          ? course.name[0].toUpperCase()
                          : '?',
                    ),
                  ),
                  title: Text(course.name),
                  subtitle: Text(
                    '${course.code} · ${course.studentCount} student(s)',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go('/courses/${course.id}/quizzes'),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.onJoin});

  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.school_outlined, size: 64),
          const SizedBox(height: 12),
          const Text('No courses yet'),
          const SizedBox(height: 8),
          const Text(
            'Join a course with a code from your teacher',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: onJoin,
            child: const Text('Join with a code'),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.failure, required this.onRetry});

  final Failure failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              failure.type == FailureType.network
                  ? Icons.wifi_off
                  : Icons.error_outline,
              size: 64,
            ),
            const SizedBox(height: 12),
            Text(failure.message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            // F7 : tout écran d'erreur propose un RETRY explicite.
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
