import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/firebase/app_config.dart';
import '../../../core/widgets/question_page.dart';
import '../../../core/widgets/ui.dart';
import '../arrival.dart';
import '../auth_providers.dart';
import '../domain/auth_repository.dart';
import 'entry_page.dart';
import 'provider_buttons.dart';

enum _Step { way, name, email, password }

/// Creating an account: with Google or Apple in one tap, or by email, one question a page, in the same frame as the questions that follow (WelcomeScreen).
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key, this.next = '/'});

  /// Where the person was going.
  final String next;

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  static const _shortest = 8;

  final _texts = {for (final s in _Step.values) s: TextEditingController()};
  final _focus = {for (final s in _Step.values) s: FocusNode()};

  /// Without Google or Apple in this build, there is no way to choose.
  late final _first = ref.read(appConfigProvider).quickSignIn ? _Step.way : _Step.name;
  late var _step = _first;
  var _forward = true;
  var _hidden = true;
  var _busy = false;
  String? _error;

  /// The address already has an account: the way out is to sign in.
  var _known = false;

  String get _name => _texts[_Step.name]!.text.trim();
  String get _email => _texts[_Step.email]!.text.trim();
  String get _password => _texts[_Step.password]!.text;

  bool _answered(_Step step) => switch (step) {
    // A first name is welcome, never required.
    _Step.way || _Step.name => true,
    _Step.email => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(_email),
    _Step.password => _password.length >= _shortest,
  };

  @override
  void initState() {
    super.initState();
    for (final text in _texts.values) {
      text.addListener(_onTyped);
    }
    ref.read(analyticsProvider).log('inscription_commence');
  }

  /// An error goes away as soon as its answer changes; a new cursor position is not a change.
  String _seen = '';
  void _onTyped() {
    final now = [for (final t in _texts.values) t.text].join('\n');
    if (now == _seen) return;
    _seen = now;
    setState(() {
      _error = null;
      _known = false;
    });
  }

  @override
  void dispose() {
    for (final text in _texts.values) {
      text.dispose();
    }
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _go(_Step step, {String? error}) {
    final typing = _focus.values.any((f) => f.hasFocus);
    setState(() {
      _forward = step.index > _step.index;
      _step = step;
      _error = error;
      _known = false;
    });
    // The keyboard stays up for someone who is typing, and does not jump up for someone who is not.
    if (typing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus[step]?.requestFocus();
      });
    }
  }

  void _back() {
    if (_busy) return;
    if (_step != _first) return _go(_Step.values[_step.index - 1]);
    _toSignIn();
  }

  void _toSignIn() =>
      context.go(Uri(path: '/connexion', queryParameters: widget.next == '/' ? null : {'de': widget.next}).toString());

  void _next() {
    if (_busy) return;
    if (!_answered(_step)) {
      return setState(
        () => _error = _step == _Step.email
            ? context.t('Vérifie ton courriel : il manque quelque chose.', 'Check your email: something is missing.')
            : context.t('Il faut 8 caractères ou plus.', 'It takes 8 characters or more.'),
      );
    }
    unawaited(HapticFeedback.selectionClick());
    ref.read(analyticsProvider).log('inscription_etape', {'etape': _step.name});
    if (_step != _Step.password) return _go(_Step.values[_step.index + 1]);
    final (email, password) = (_email, _password);
    _enter('courriel', (auth) => auth.signUp(email, password));
  }

  Future<void> _enter(String method, Future<void> Function(AuthRepository auth) action) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _known = false;
    });
    final arrival = ref.read(arrivalProvider.notifier)..expect(_name);
    final analytics = ref.read(analyticsProvider);
    try {
      await action(ref.read(authRepositoryProvider));
      analytics.log('inscription_reussie', {'methode': method});
      TextInput.finishAutofillContext();
      // Still busy on purpose: the guard opens the welcome as soon as the profile is there.
    } on SignInCancelled {
      arrival.forget();
      if (mounted) setState(() => _busy = false);
    } catch (error) {
      arrival.forget();
      if (!mounted) return;
      final failure = Failure.from(error);
      final message = failureText(context, error);
      _busy = false;
      // The mistake is shown where it can be fixed.
      if (const {'existe', 'courriel'}.contains(failure.reason)) {
        _go(_Step.email, error: message);
        setState(() => _known = failure.reason == 'existe');
      } else {
        setState(() => _error = message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: AnimatedSwitcher(
        duration: Duration(milliseconds: still ? 0 : 320),
        child: _step == _Step.way ? _ways(context) : _steps(context, still),
      ),
    );
  }

  Widget _steps(BuildContext context, bool still) {
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 24, 6),
                child: Row(
                  spacing: 8,
                  children: [
                    IconButton(
                      tooltip: context.t('Retour', 'Back'),
                      onPressed: _busy ? null : _back,
                      icon: const Icon(Icons.arrow_back),
                    ),
                    Expanded(
                      child: StepBar(step: math.max(0, _step.index - 1), total: _Step.values.length - 1),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: still ? 0 : 320),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, a) {
                    final entering = child.key == ValueKey(_step);
                    return FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: Tween(
                          begin: Offset(entering == _forward ? 0.16 : -0.16, 0),
                          end: Offset.zero,
                        ).animate(a),
                        child: child,
                      ),
                    );
                  },
                  child: KeyedSubtree(key: ValueKey(_step), child: _question(context, _step)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ways(BuildContext context) => EntryPage(
    onBack: _busy ? null : _back,
    title: context.t('Crée ton compte', 'Create your account'),
    line: context.t(
      'Il garde ta cuisine, tes allergies et tes plats favoris, même si tu changes de téléphone.',
      'It keeps your kitchen, allergies and favourite dishes, even on a new phone.',
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProviderButtons(onChosen: _busy ? null : _enter),
        const OrLine(),
        OutlinedButton.icon(
          onPressed: _busy ? null : _next,
          icon: const Icon(Icons.mail_outline, size: 20),
          label: Text(context.t('Continuer avec un courriel', 'Continue with email')),
        ),
        if (_error case final error?) _mistake(context, error),
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: 20),
            child: Center(child: CircularProgressIndicator()),
          ),
        _member(context),
      ],
    ),
  );

  Widget _mistake(BuildContext context, String error) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Semantics(
      liveRegion: true,
      child: Text(error, style: TextStyle(color: context.palette.chili)),
    ),
  );

  Widget _member(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextButton(
      onPressed: _busy ? null : _toSignIn,
      child: Text(context.t('J’ai déjà un compte', 'I already have an account')),
    ),
  );

  Widget _question(BuildContext context, _Step step) {
    final p = context.palette;
    final theme = Theme.of(context);
    final (title, line) = switch (step) {
      _Step.way || _Step.name => (
        context.t('Comment tu t’appelles ?', 'What’s your name?'),
        context.t('Ton compte est prêt en trois étapes.', 'Your account is ready in three steps.'),
      ),
      _Step.email => (
        context.t('Quel est ton courriel ?', 'What’s your email?'),
        context.t(
          'Il garde ta cuisine et tes allergies, même si tu changes de téléphone.',
          'It keeps your kitchen and your allergies, even on a new phone.',
        ),
      ),
      _Step.password => (
        context.t('Choisis un mot de passe', 'Choose a password'),
        context.t('C’est la dernière étape.', 'This is the last step.'),
      ),
    };
    final enough = _answered(_Step.password);
    return QuestionPage(
      title: title,
      line: line,
      busy: _busy,
      onDone: _next,
      action: switch (step) {
        _Step.name when _name.isEmpty => context.t('Continuer sans prénom', 'Continue without a name'),
        _Step.password => context.t('Créer mon compte', 'Create my account'),
        _ => context.t('Continuer', 'Continue'),
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _field(context, step),
          if (step == _Step.password)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                spacing: 8,
                children: [
                  Icon(
                    enough ? Icons.check_circle : Icons.circle_outlined,
                    size: context.iconSize(20),
                    color: enough ? p.leaf : p.control,
                  ),
                  Expanded(
                    child: Text(
                      context.t('8 caractères ou plus', '8 characters or more'),
                      style: theme.textTheme.bodyMedium?.copyWith(color: enough ? p.ink : p.muted),
                    ),
                  ),
                ],
              ),
            ),
          if (_error case final error? when step == _step) _mistake(context, error),
          if (_known && step == _Step.email)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton(onPressed: _toSignIn, child: Text(context.t('Me connecter', 'Sign in'))),
            ),
          if (step == _Step.name && _first == _Step.name) _member(context),
        ],
      ),
    );
  }

  Widget _field(BuildContext context, _Step step) {
    final password = step == _Step.password;
    return TextField(
      controller: _texts[step],
      focusNode: _focus[step],
      enabled: !_busy,
      maxLength: step == _Step.name ? 40 : null,
      style: Theme.of(context).textTheme.titleLarge,
      keyboardType: switch (step) {
        _Step.way || _Step.name => TextInputType.name,
        _Step.email => TextInputType.emailAddress,
        _Step.password => TextInputType.visiblePassword,
      },
      textCapitalization: step == _Step.name ? TextCapitalization.words : TextCapitalization.none,
      autocorrect: false,
      enableSuggestions: step == _Step.name,
      obscureText: password && _hidden,
      autofillHints: [
        switch (step) {
          _Step.way || _Step.name => AutofillHints.givenName,
          _Step.email => AutofillHints.email,
          _Step.password => AutofillHints.newPassword,
        },
      ],
      textInputAction: password ? TextInputAction.done : TextInputAction.next,
      // The keyboard stays: the next question takes it over.
      onEditingComplete: () {},
      onSubmitted: (_) => _next(),
      decoration: InputDecoration(
        counterText: '',
        labelText: switch (step) {
          _Step.way || _Step.name => context.t('Ton prénom', 'Your first name'),
          _Step.email => context.t('Courriel', 'Email'),
          _Step.password => context.t('Mot de passe', 'Password'),
        },
        suffixIcon: password
            ? IconButton(
                tooltip: _hidden
                    ? context.t('Afficher le mot de passe', 'Show password')
                    : context.t('Masquer le mot de passe', 'Hide password'),
                onPressed: () => setState(() => _hidden = !_hidden),
                icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
              )
            : null,
      ),
    );
  }
}
