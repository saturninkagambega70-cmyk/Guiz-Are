import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../domain/challenge.dart';
import 'challenge_detail_cubit.dart';
import 'challenges_bloc.dart';
import 'html_preview.dart';

class ChallengePage extends StatelessWidget {
  const ChallengePage({super.key, required this.challengeId});

  final String challengeId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ChallengeDetailCubit(repository: getIt<ChallengeRepository>())..load(challengeId),
      child: _ChallengeView(challengeId: challengeId),
    );
  }
}

class _ChallengeView extends StatefulWidget {
  const _ChallengeView({required this.challengeId});

  final String challengeId;

  @override
  State<_ChallengeView> createState() => _ChallengeViewState();
}

class _ChallengeViewState extends State<_ChallengeView> {
  int _selectedFile = 0;
  int _tabIndex = 1;
  final Map<String, TextEditingController> _controllers = {};

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(ChallengeFile file) {
    return _controllers.putIfAbsent(
      file.name,
      () => TextEditingController(text: file.content),
    );
  }

  void _syncControllers(List<ChallengeFile> files) {
    for (final f in files) {
      final c = _controllers[f.name];
      if (c != null && c.text != f.content) {
        c.value = c.value.copyWith(
          text: f.content,
          selection: TextSelection.collapsed(offset: f.content.length.clamp(0, f.content.length)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ChallengeDetailCubit, ChallengeDetailState>(
      listenWhen: (prev, curr) => curr is ChallengeDetailLoaded,
      listener: (context, state) {
        if (state is ChallengeDetailLoaded) _syncControllers(state.files);
      },
      buildWhen: (prev, curr) {
        if (prev.runtimeType != curr.runtimeType) return true;
        if (prev is ChallengeDetailLoaded && curr is ChallengeDetailLoaded) {
          return prev.challenge != curr.challenge ||
              prev.running != curr.running ||
              prev.runResult != curr.runResult ||
              prev.runFailure != curr.runFailure ||
              prev.nextChallengeId != curr.nextChallengeId ||
              prev.prevChallengeId != curr.prevChallengeId;
        }
        return true;
      },
      builder: (context, state) {
        return switch (state) {
          ChallengeDetailLoading() => Scaffold(
              appBar: AppBar(title: const Text('Challenge')),
              body: const Center(child: CircularProgressIndicator()),
            ),
          ChallengeDetailError(:final failure) => Scaffold(
              appBar: AppBar(title: const Text('Challenge')),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(failure.message, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => context.read<ChallengeDetailCubit>().load(widget.challengeId),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ChallengeDetailLoaded() => _buildLoaded(context, state),
        };
      },
    );
  }

  Widget _buildLoaded(BuildContext context, ChallengeDetailLoaded state) {
    final challenge = state.challenge;
    final files = state.files;
    if (_selectedFile >= files.length) _selectedFile = 0;
    final selected = files[_selectedFile];

    return Scaffold(
      appBar: AppBar(
        title: Text(challenge.title),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 980;
          final instructions = _InstructionsPanel(challenge: challenge);
          final editor = _EditorPanel(
            files: files,
            selectedIndex: _selectedFile,
            onSelect: (i) => setState(() => _selectedFile = i),
            controller: _controllerFor(selected),
            onChanged: (value) => context.read<ChallengeDetailCubit>().updateFile(selected.name, value),
            onRun: () => context.read<ChallengeDetailCubit>().run(),
            running: state.running,
          );
          final results = _ResultsPanel(
            state: state,
            preview: _buildPreview(challenge, files),
            onPrev: state.prevChallengeId == null ? null : () => context.go('/courses/${challenge.courseId}/challenges/${state.prevChallengeId}'),
            onNext: state.nextChallengeId == null ? null : () => context.go('/courses/${challenge.courseId}/challenges/${state.nextChallengeId}'),
          );

          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 340, child: instructions),
                const VerticalDivider(width: 1),
                Expanded(child: editor),
                const VerticalDivider(width: 1),
                SizedBox(width: 360, child: results),
              ],
            );
          }

          final tabs = [instructions, editor, results];
          return Column(
            children: [
              Material(
                color: Theme.of(context).colorScheme.surface,
                child: Row(
                  children: [
                    for (var i = 0; i < 3; i++)
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _tabIndex = i),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: _tabIndex == i
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                            ),
                            child: Text(
                              const ['Instructions', 'Code', 'Tests'][i],
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: _tabIndex == i ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(child: IndexedStack(index: _tabIndex, children: tabs)),
            ],
          );
        },
      ),
    );
  }

  Widget? _buildPreview(Challenge challenge, List<ChallengeFile> files) {
    if (challenge.language != ChallengeLanguage.html && challenge.language != ChallengeLanguage.css) {
      return null;
    }
    final html = files.where((f) => f.name.endsWith('.html') || f.name.endsWith('.htm')).map((f) => f.content).join('\n');
    final css = files.where((f) => f.name.endsWith('.css')).map((f) => f.content).join('\n');
    return SizedBox(
      height: 220,
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border.all(color: const Color(0xFF858591), width: 1.5)),
        child: buildHtmlPreview(html, css),
      ),
    );
  }
}

class _InstructionsPanel extends StatelessWidget {
  const _InstructionsPanel({required this.challenge});

  final Challenge challenge;

  String _langLabel(ChallengeLanguage l) => switch (l) {
        ChallengeLanguage.html => 'HTML',
        ChallengeLanguage.css => 'CSS',
        ChallengeLanguage.js => 'JavaScript',
        ChallengeLanguage.python => 'Python',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(_langLabel(challenge.language), style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        Text(challenge.title, style: theme.textTheme.headlineMedium),
        if (challenge.completed) ...[
          const SizedBox(height: 8),
          Chip(
            avatar: const Icon(Icons.check_circle, size: 18),
            label: const Text('Completed'),
          ),
        ],
        const SizedBox(height: 16),
        Text(challenge.description, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 24),
        Text('Tests to pass', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final t in challenge.tests)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('• ', style: TextStyle(fontSize: 18)),
                Expanded(child: Text(t.text, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
      ],
    );
  }
}

class _EditorPanel extends StatelessWidget {
  const _EditorPanel({
    required this.files,
    required this.selectedIndex,
    required this.onSelect,
    required this.controller,
    required this.onChanged,
    required this.onRun,
    required this.running,
  });

  final List<ChallengeFile> files;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onRun;
  final bool running;

  @override
  Widget build(BuildContext context) {
    final selected = files[selectedIndex];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (files.length > 1)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (var i = 0; i < files.length; i++)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 0, 0),
                    child: ChoiceChip(
                      label: Text(files[i].name),
                      selected: i == selectedIndex,
                      onSelected: (_) => onSelect(i),
                    ),
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  selected.name + (selected.editable ? '' : ' (read-only)'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              FilledButton.icon(
                onPressed: running ? null : onRun,
                icon: running
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow),
                label: Text(running ? 'Running...' : 'Run tests'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF134E3A),
                border: Border.all(color: const Color(0xFF2D6A4F), width: 1.5),
              ),
              child: TextField(
                controller: controller,
                onChanged: selected.editable ? onChanged : null,
                readOnly: !selected.editable,
                maxLines: null,
                expands: true,
                keyboardType: TextInputType.multiline,
                autocorrect: false,
                enableSuggestions: false,
                cursorColor: const Color(0xFFF1BE32),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 16,
                  color: Color(0xFFF5F6F7),
                  height: 1.5,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.all(16),
                  hintText: 'Write your code here...',
                  hintStyle: TextStyle(color: Color(0xFFD0D0D5)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ResultsPanel extends StatelessWidget {
  const _ResultsPanel({required this.state, required this.preview, this.onNext, this.onPrev});

  final ChallengeDetailLoaded state;
  final Widget? preview;
  final VoidCallback? onNext;
  final VoidCallback? onPrev;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = state.runResult;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Test results', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        if (state.runFailure != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(state.runFailure!.message, style: TextStyle(color: theme.colorScheme.error)),
            ),
          ),
        if (result == null && state.runFailure == null)
          const Text('Run your code to see test results.'),
        if (result != null) ...[
          _StatusBanner(status: result.status),
          const SizedBox(height: 12),
          for (final t in result.results)
            Card(
              child: ListTile(
                leading: Icon(
                  t.passed ? Icons.check_circle : Icons.cancel,
                  color: t.passed ? const Color(0xFF00471B) : const Color(0xFFF82153),
                ),
                title: Text(t.text),
                subtitle: t.message.isNotEmpty ? Text(t.message) : null,
              ),
            ),
          if (result.stdout.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Console output', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            _ConsoleBox(text: result.stdout),
          ],
          if (result.stderr.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Errors', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            _ConsoleBox(text: result.stderr, isError: true),
          ],
        ],
        if (preview != null) ...[
          const SizedBox(height: 16),
          Text('Preview', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          preview!,
        ],
        const SizedBox(height: 24),
        Row(
          children: [
            if (onPrev != null) Expanded(child: OutlinedButton(onPressed: onPrev, child: const Text('Previous'))),
            if (onPrev != null && onNext != null) const SizedBox(width: 12),
            if (onNext != null) Expanded(child: FilledButton(onPressed: onNext, child: const Text('Next'))),
          ],
        ),
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final passed = status == 'passed';
    final bg = passed ? const Color(0xFFACD157) : const Color(0xFFF82153);
    final fg = passed ? const Color(0xFF0B3D2E) : Colors.white;
    final label = switch (status) {
      'passed' => 'All tests passed!',
      'failed' => 'Some tests failed.',
      'timeout' => 'Timed out.',
      'error' => 'Error while running.',
      _ => status,
    };
    return Container(
      padding: const EdgeInsets.all(12),
      color: bg,
      child: Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 18)),
    );
  }
}

class _ConsoleBox extends StatelessWidget {
  const _ConsoleBox({required this.text, this.isError = false});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      color: const Color(0xFF0B3D2E),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 14,
          color: isError ? const Color(0xFFF82153) : const Color(0xFFF5F6F7),
        ),
      ),
    );
  }
}
