import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import 'challenges_bloc.dart';

class ChallengeCreatePage extends StatefulWidget {
  const ChallengeCreatePage({super.key, required this.courseId});

  final String courseId;

  @override
  State<ChallengeCreatePage> createState() => _ChallengeCreatePageState();
}

class _ChallengeCreatePageState extends State<ChallengeCreatePage> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _section = TextEditingController(text: 'Part 1');
  final _description = TextEditingController();
  final _fileName = TextEditingController(text: 'script.js');
  final _fileContent = TextEditingController(text: '// Write starter code here\n');
  String _language = 'js';
  bool _saving = false;
  String? _error;

  final List<_TestControllers> _tests = [
    _TestControllers(text: 'Test 1', code: "assert(true, 'should pass');"),
  ];

  @override
  void dispose() {
    _title.dispose();
    _section.dispose();
    _description.dispose();
    _fileName.dispose();
    _fileContent.dispose();
    for (final t in _tests) {
      t.dispose();
    }
    super.dispose();
  }

  void _onLanguageChanged(String lang) {
    setState(() {
      _language = lang;
      _fileName.text = switch (lang) {
        'html' => 'index.html',
        'css' => 'styles.css',
        'python' => 'main.py',
        _ => 'script.js',
      };
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = getIt<ChallengeRepository>();
    final result = await repo.create(
      courseId: widget.courseId,
      title: _title.text.trim(),
      description: _description.text.trim(),
      section: _section.text.trim(),
      language: _language,
      files: [
        {'name': _fileName.text.trim(), 'content': _fileContent.text, 'editable': true},
      ],
      tests: [
        for (var i = 0; i < _tests.length; i++)
          {
            'id': 't${i + 1}',
            'text': _tests[i].text.text.trim(),
            'code': _tests[i].code.text,
          },
      ],
    );
    if (!mounted) return;
    result.fold(
      (f) => setState(() {
        _saving = false;
        _error = f.message;
      }),
      (_) {
        setState(() => _saving = false);
        context.pop();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create challenge')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title'),
              validator: (v) => (v == null || v.trim().length < 2) ? 'Title required' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _section,
              decoration: const InputDecoration(labelText: 'Section / Part (e.g. Part 1: Basics)'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Section required' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _description,
              decoration: const InputDecoration(labelText: 'Instructions'),
              maxLines: 4,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _language,
              decoration: const InputDecoration(labelText: 'Language'),
              items: const [
                DropdownMenuItem(value: 'html', child: Text('HTML')),
                DropdownMenuItem(value: 'css', child: Text('CSS')),
                DropdownMenuItem(value: 'js', child: Text('JavaScript')),
                DropdownMenuItem(value: 'python', child: Text('Python')),
              ],
              onChanged: (v) => _onLanguageChanged(v ?? 'js'),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _fileName,
              decoration: const InputDecoration(labelText: 'Starter file name'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'File name required' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _fileContent,
              decoration: const InputDecoration(labelText: 'Starter code'),
              maxLines: 8,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
            const SizedBox(height: 24),
            Text('Tests', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (var i = 0; i < _tests.length; i++) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _tests[i].text,
                        decoration: InputDecoration(labelText: 'Test ${i + 1} label'),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _tests[i].code,
                        decoration: const InputDecoration(labelText: 'Test code (assert/JS/Python)'),
                        maxLines: 3,
                        style: const TextStyle(fontFamily: 'monospace'),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                      if (_tests.length > 1)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => setState(() => _tests.removeAt(i).dispose()),
                            child: const Text('Remove'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              onPressed: () => setState(() => _tests.add(_TestControllers(text: '', code: ''))),
              icon: const Icon(Icons.add),
              label: const Text('Add test'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: Text(_saving ? 'Creating...' : 'Create challenge'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TestControllers {
  _TestControllers({required String text, required String code})
      : text = TextEditingController(text: text),
        code = TextEditingController(text: code);
  final TextEditingController text;
  final TextEditingController code;
  void dispose() {
    text.dispose();
    code.dispose();
  }
}
