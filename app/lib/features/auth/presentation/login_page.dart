/// Écran de connexion — F7 (loading / error / content) et F10
/// (validation client + erreurs serveur 422 affichées À CÔTÉ du champ).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/failure.dart';
import '../../../core/widgets/app_logo.dart';
import 'auth_bloc.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  /// Erreurs serveur par champ (F10 : on les retire au fur et à mesure de la saisie).
  final Map<String, String> _serverErrors = {};

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    // Validation CLIENT avant tout appel réseau.
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(_serverErrors.clear);
    context.read<AuthBloc>().add(
      AuthLoginRequested(email: _email.text, password: _password.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in')),
      body: BlocConsumer<AuthBloc, AuthState>(
        listenWhen: (p, c) =>
            c is AuthStateUnauthenticated && c.failure != null,
        listener: (context, state) {
          final failure = (state as AuthStateUnauthenticated).failure!;
          if (failure.type == FailureType.validation) {
            // F10 : les 422 du serveur sont rangées par champ.
            setState(() {
              _serverErrors
                ..clear()
                ..addEntries(
                  failure.fieldErrors.map((e) => MapEntry(e.name, e.message)),
                );
            });
          }
        },
        builder: (context, state) {
          final isLoading = state is AuthStateLoading;
          final failure = state is AuthStateUnauthenticated
              ? state.failure
              : null;

          // Erreur globale (hors validation) : bandeau en haut avec le message.
          final globalError =
              failure != null && failure.type != FailureType.validation
              ? failure.message
              : null;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  const Center(child: AppLogo(size: 88)),
                  const SizedBox(height: 16),
                  Text('QuizArena', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  Text('Learn, practice, and get certified.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 24),
                  if (globalError != null) ...[
                    MaterialBanner(
                      content: Text(globalError),
                      leading: const Icon(Icons.error_outline),
                      actions: [
                        TextButton(
                          onPressed: () => context.read<AuthBloc>().add(
                            const AuthSessionExpired(),
                          ),
                          child: const Text('Dismiss'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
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
                    autofillHints: const [AutofillHints.password],
                    enabled: !isLoading,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      errorText: _serverErrors['password'],
                    ),
                    validator: (v) => (v == null || v.isEmpty)
                        ? 'Password is required'
                        : null,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 24),
                  // F7 : état loading explicite, bouton désactivé pour éviter les doubles envois.
                  FilledButton(
                    onPressed: isLoading ? null : _submit,
                    child: isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Sign in'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: isLoading ? null : () => context.go('/register'),
                    child: const Text('No account? Create one'),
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
