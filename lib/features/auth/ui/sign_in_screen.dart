import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/firebase/app_config.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/async_view.dart';
import '../arrival.dart';
import '../auth_providers.dart';
import '../domain/auth_repository.dart';
import 'entry_page.dart';
import 'provider_buttons.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidePassword = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(String method, Future<void> Function(AuthRepository auth) action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    // Google and Apple may open a new account from here: its welcome is the same.
    final arrival = ref.read(arrivalProvider.notifier)..expect('');
    try {
      await action(ref.read(authRepositoryProvider));
      ref.read(analyticsProvider).log('connexion_reussie', {'methode': method});
    } on SignInCancelled {
      // The user closed the window: nothing to report.
      arrival.forget();
    } catch (error) {
      arrival.forget();
      if (mounted) setState(() => _error = failureText(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final (email, password) = (_email.text.trim(), _password.text);
    _run('courriel', (auth) => auth.signIn(email, password));
  }

  void _create() {
    final uri = GoRouterState.of(context).uri;
    context.go(uri.replace(path: '/creer-compte').toString());
  }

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
    return EntryPage(
      title: context.t('Content de te revoir', 'Good to see you again'),
      line: context.t('Ta cuisine t’attend.', 'Your kitchen is waiting.'),
      child: Form(
        key: _form,
        // After a failed submit, an error clears as soon as the field is fixed.
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (ref.watch(appConfigProvider).quickSignIn) ...[
                ProviderButtons(onChosen: _busy ? null : _run),
                const OrLine(),
              ],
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
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                  labelText: context.t('Mot de passe', 'Password'),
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
                validator: (value) =>
                    (value ?? '').isEmpty ? context.t('Écris ton mot de passe.', 'Enter your password.') : null,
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
                    : Text(context.t('Me connecter', 'Sign in')),
              ),
              TextButton(
                onPressed: _busy ? null : _reset,
                child: Text(context.t('Mot de passe oublié', 'Forgot password')),
              ),
              OutlinedButton(
                onPressed: _busy ? null : _create,
                child: Text(context.t('Créer un compte', 'Create an account')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
