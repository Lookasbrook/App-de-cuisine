import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../core/firebase/app_config.dart';
import '../domain/auth_repository.dart';

/// The quick ways in, when this build has them: Google, and Apple (first on an iPhone, as people expect there).
class ProviderButtons extends ConsumerWidget {
  const ProviderButtons({super.key, required this.onChosen});

  /// Null while something is running.
  final void Function(String method, Future<void> Function(AuthRepository auth) action)? onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    final choose = onChosen;
    final buttons = [
      if (config.googleSignIn)
        // Google's light button: white, grey outline, the official G unaltered (assets/brand/README.md).
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF1F1F1F),
            side: const BorderSide(color: Color(0xFF747775)),
          ),
          onPressed: choose == null ? null : () => choose('google', (auth) => auth.signInWithGoogle()),
          icon: Image.asset('assets/brand/google-g.png', width: 20, height: 20, excludeFromSemantics: true),
          label: Text(context.t('Continuer avec Google', 'Continue with Google')),
        ),
      // A custom Sign in with Apple button must be recognisable at a glance: black, Apple logo, same size as the others.
      if (config.appleSignIn)
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white),
          onPressed: choose == null ? null : () => choose('apple', (auth) => auth.signInWithApple()),
          icon: const Icon(Icons.apple, size: 22),
          label: Text(context.t('Continuer avec Apple', 'Continue with Apple')),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: Theme.of(context).platform == TargetPlatform.iOS ? buttons.reversed.toList() : buttons,
    );
  }
}

/// « Or », between the quick ways in and the email.
class OrLine extends StatelessWidget {
  const OrLine({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18),
    child: Row(
      spacing: 12,
      children: [
        const Expanded(child: Divider()),
        Text(context.t('ou', 'or'), style: Theme.of(context).textTheme.bodySmall),
        const Expanded(child: Divider()),
      ],
    ),
  );
}
