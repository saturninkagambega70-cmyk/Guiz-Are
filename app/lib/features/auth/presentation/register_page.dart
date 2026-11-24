/// Écran d'inscription — mêmes exigences F7/F10 que le login,
/// + choix du rôle (teacher/student) qui conditionne les permissions côté serveur (A7).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/failure.dart';
import '../domain/user.dart';
import 'auth_bloc.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  UserRole _role = UserRole.student;
  final Map<String, String> _serverErrors = {};

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(_serverErrors.clear);
    context.read<AuthBloc>().add(
      AuthRegisterRequested(
        email: _email.text,
        password: _password.text,
        displayName: _name.text,
        role: _role,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: BlocConsumer<AuthBloc, AuthState>(
        listenWhen: (p, c) =>
            c is AuthStateUnauthenticated && c.failure != null,
        listener: (context, state) {
          final failure = (state as AuthStateUnauthenticated).failure!;
          if (failure.type == FailureType.validation ||
              failure.type == FailureType.conflict) {
            setState(() {
              _serverErrors.clear();
              if (failure.fieldErrors.isEmpty) {
                // 409 email dupliqué : erreur globale sur le champ email.
                _serverErrors['email'] = failure.message;
              } else {
                _serverErrors.addEntries(
                  failure.fieldErrors.map((e) => MapEntry(e.name, e.message)),
                );
              }
            });
          }
        },
        builder: (context, state) {
          final isLoading = state is AuthStateLoading;
          final failure = state is AuthStateUnauthenticated
              ? state.failure
              : null;
          final globalError = failure != null && _serverErrors.isEmpty
              ? failure.message
              : null;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (globalError != null) ...[
                    MaterialBanner(
                      content: Text(globalError),
                      leading: const Icon(Icons.error_outline),
                      actions: [
                        TextButton(
                          onPressed: () => setState(() {}),
                          child: const Text('Dismiss'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: _name,
                    enabled: !isLoading,
                    decoration: InputDecoration(
                      labelText: 'Display name',
                      errorText: _serverErrors['displayName'],
                    ),
                    validator: (v) {
                      final t = v?.trim() ?? '';
                      if (t.length < 2) return 'At least 2 characters';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    enabled: !isLoading,
                    decoration: InputDecoration(
                      labelText: 'Email',
                      errorText: _serverErrors['email'],
                    ),
                    validator: (v) {
                      final value = v?.trim() ?? '';
                      if (value.isEmpty) return 'Email is required';
                      if (!value.contains('@') || !value.contains('.')) {
                        return 'Enter a valid email';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    enabled: !isLoading,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      helperText: 'At least 10 characters',
                      errorText: _serverErrors['password'],
                    ),
                    validator: (v) {
                      if (v == null || v.length < 10) {
                        return 'At least 10 characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  // Le rôle décide des permissions côté serveur (A7) : on l'expose ici.
                  SegmentedButton<UserRole>(
                    segments: const [
                      ButtonSegment(
                        value: UserRole.student,
                        label: Text('Student'),
                      ),
                      ButtonSegment(
                        value: UserRole.teacher,
                        label: Text('Teacher'),
                      ),
                    ],
                    selected: {_role},
                    onSelectionChanged: isLoading
                        ? null
                        : (s) => setState(() => _role = s.first),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: isLoading ? null : _submit,
                    child: isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Create account'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: isLoading ? null : () => context.go('/login'),
                    child: const Text('Already have an account? Sign in'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
