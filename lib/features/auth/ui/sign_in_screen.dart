import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/firebase/app_config.dart';
import '../../../app/brand.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/async_view.dart';
import '../../onboarding/ui/widgets/cook_scene.dart';
import '../../onboarding/ui/widgets/table_page.dart';
import '../auth_providers.dart';
import '../domain/auth_repository.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _creating = false;
  bool _hidePassword = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(String method, Future<void> Function(AuthRepository auth) action, {bool signUp = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(ref.read(authRepositoryProvider));
      ref.read(analyticsProvider).log(signUp ? 'inscription_reussie' : 'connexion_reussie', {'methode': method});
    } on SignInCancelled {
      // The user closed the window: nothing to report.
    } catch (error) {
      if (mounted) setState(() => _error = failureText(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final (email, password) = (_email.text.trim(), _password.text);
    _run(
      'courriel',
      (auth) => _creating ? auth.signUp(email, password) : auth.signIn(email, password),
      signUp: _creating,
    );
  }

  void _toggleMode() => setState(() {
    _creating = !_creating;
    _error = null;
  });

  Future<void> _reset() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      return setState(
        () => _error = context.t('Écris ton courriel, puis réessaie.', 'Enter your email, then try again.'),
      );
    }
    setState(() => _error = null);
    try {
      await ref.read(authRepositoryProvider).sendPasswordReset(email);
    } catch (error) {
      final failure = Failure.from(error);
      // An unknown address gets the same answer as a known one.
      if (failure.reason != 'identifiants') {
        if (mounted) setState(() => _error = failure.message);
        return;
      }
    }
    if (mounted) {
      showMessage(
        context,
        context.t('Si un compte existe, un courriel vient de partir.', 'If an account exists, an email is on its way.'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final config = ref.watch(appConfigProvider);
    return TablePage(
      share: 0.29,
      sheet: true,
      stage: const CookScene(act: CookAct.toss, loops: 4),
      over: Text(appName, style: theme.textTheme.headlineSmall?.copyWith(color: context.palette.onHero)),
      child: Form(
        key: _form,
        // After a failed submit, an error clears as soon as the field is fixed.
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _creating
                    ? context.t('Crée ton compte', 'Create your account')
                    : context.t('Content de te revoir', 'Good to see you again'),
                style: theme.textTheme.displaySmall,
              ),
              const SizedBox(height: 8),
              Text(
                _creating
                    ? context.t(
                        'Ta cuisine, tes allergies et tes plats préférés te suivent partout.',
                        'Your kitchen, your allergies and your favourite dishes follow you.',
                      )
                    : context.t('Ta cuisine t’attend.', 'Your kitchen is waiting.'),
                style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.muted),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autofillHints: [AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: context.t('Courriel', 'Email'),
                  prefixIcon: const Icon(Icons.mail_outline),
                ),
                validator: (value) =>
                    (value ?? '').contains('@') ? null : context.t('Écris ton courriel.', 'Enter your email.'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                enabled: !_busy,
                obscureText: _hidePassword,
                autofillHints: [_creating ? AutofillHints.newPassword : AutofillHints.password],
                decoration: InputDecoration(
                  labelText: context.t('Mot de passe', 'Password'),
                  helperText: _creating ? context.t('8 caractères ou plus.', '8 characters or more.') : null,
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _hidePassword
                        ? context.t('Afficher le mot de passe', 'Show password')
                        : context.t('Masquer le mot de passe', 'Hide password'),
                    onPressed: () => setState(() => _hidePassword = !_hidePassword),
                    icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  ),
                ),
                onFieldSubmitted: (_) => _submit(),
                validator: (value) => (value ?? '').isEmpty
                    ? context.t('Écris ton mot de passe.', 'Enter your password.')
                    : (_creating && value!.length < 8
                          ? context.t('8 caractères ou plus.', '8 characters or more.')
                          : null),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: context.palette.onLeaf),
                      )
                    : Text(
                        _creating
                            ? context.t('Créer mon compte', 'Create my account')
                            : context.t('Me connecter', 'Sign in'),
                      ),
              ),
              TextButton(
                onPressed: _busy ? null : _toggleMode,
                child: Text(
                  _creating
                      ? context.t('J’ai déjà un compte', 'I already have an account')
                      : context.t('Créer un compte', 'Create an account'),
                ),
              ),
              if (!_creating)
                TextButton(
                  onPressed: _busy ? null : _reset,
                  child: Text(context.t('Mot de passe oublié', 'Forgot password')),
                ),
              if (config.googleSignIn || config.appleSignIn) ...[
                const SizedBox(height: 16),
                Row(
                  spacing: 12,
                  children: [
                    const Expanded(child: Divider()),
                    Text(context.t('ou', 'or'), style: theme.textTheme.bodySmall),
                    const Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 16),
                if (config.googleSignIn)
                  // Google's light button: white, grey outline, the official G unaltered (assets/brand/README.md).
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF1F1F1F),
                      side: const BorderSide(color: Color(0xFF747775)),
                    ),
                    onPressed: _busy ? null : () => _run('google', (auth) => auth.signInWithGoogle()),
                    icon: Image.asset('assets/brand/google-g.png', width: 20, height: 20, excludeFromSemantics: true),
                    label: Text(context.t('Continuer avec Google', 'Continue with Google')),
                  ),
                if (config.googleSignIn && config.appleSignIn) const SizedBox(height: 12),
                // A custom Sign in with Apple button must be recognisable at a glance: black, Apple logo, same size as the others.
                if (config.appleSignIn)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white),
                    onPressed: _busy ? null : () => _run('apple', (auth) => auth.signInWithApple()),
                    icon: const Icon(Icons.apple, size: 22),
                    label: Text(context.t('Continuer avec Apple', 'Continue with Apple')),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
