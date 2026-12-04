import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_logo.dart';
import '../../auth/presentation/auth_bloc.dart';

class LandingPage extends StatelessWidget {
  const LandingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isAuth = context.watch<AuthBloc>().state is AuthStateAuthenticated;
    final theme = Theme.of(context);

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppLogo(size: 120),
              const SizedBox(height: 32),
              Text(
                'Learn at your own pace, one step at a time.',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 32),
              FilledButton(
                onPressed: () => context.go(isAuth ? '/courses' : '/courses'),
                child: const Text('Explore courses'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
