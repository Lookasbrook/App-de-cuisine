import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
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
      if (mounted) setState(() => _error = Failure.from(error).message);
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
    if (!email.contains('@')) return setState(() => _error = 'Écris ton courriel, puis réessaie.');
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
    if (mounted) showMessage(context, 'Si un compte existe, un courriel vient de partir.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: PageBody(
        maxWidth: 420,
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
            children: [
              Text(
                'Cuisine avec ce que tu as',
                style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text('Des recettes validées par de vraies cuisinières.'),
              const SizedBox(height: 32),
              TextFormField(
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Courriel'),
                validator: (value) => (value ?? '').contains('@') ? null : 'Écris ton courriel.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                enabled: !_busy,
                obscureText: true,
                autofillHints: [_creating ? AutofillHints.newPassword : AutofillHints.password],
                decoration: const InputDecoration(labelText: 'Mot de passe'),
                onFieldSubmitted: (_) => _submit(),
                validator: (value) => (value ?? '').isEmpty
                    ? 'Écris ton mot de passe.'
                    : (_creating && value!.length < 8 ? '8 caractères ou plus.' : null),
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
                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(_creating ? 'Créer mon compte' : 'Me connecter'),
              ),
              TextButton(
                onPressed: _busy ? null : _toggleMode,
                child: Text(_creating ? "J'ai déjà un compte" : 'Créer un compte'),
              ),
              if (!_creating) TextButton(onPressed: _busy ? null : _reset, child: const Text('Mot de passe oublié')),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _busy ? null : () => _run('google', (auth) => auth.signInWithGoogle()),
                child: const Text('Continuer avec Google'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _busy ? null : () => _run('apple', (auth) => auth.signInWithApple()),
                child: const Text('Continuer avec Apple'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
