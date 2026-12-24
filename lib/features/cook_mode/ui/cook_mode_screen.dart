import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/clock.dart';
import '../../../core/failure.dart';
import '../../../core/firebase/feature_flags.dart';
import '../../../core/screen_awake.dart';
import '../../../core/voice.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../agent/ui/ask_agent_sheet.dart';
import '../../auth/auth_providers.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../cooking.dart';
import '../data/cook_history_repository.dart';
import '../domain/cook_history.dart';
import '../domain/cooking.dart';
import '../domain/step_ingredients.dart';
import '../domain/voice_command.dart';
import 'cook_ingredients.dart';
import 'timer_bars.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../recipe/data/recipe_repository.dart';
import '../../recipe/domain/recipe.dart';
import '../../recipe/domain/step_text.dart';
import '../../recipe/ui/rating.dart';
import '../../recipe/ui/recipe_screen.dart';
import '../../report/ui/report_sheet.dart';

class CookModeScreen extends ConsumerStatefulWidget {
  const CookModeScreen({super.key, required this.recipeId, this.servings});

  final String recipeId;

  /// The portions chosen on the recipe sheet; the recipe's own when absent.
  final int? servings;

  @override
  ConsumerState<CookModeScreen> createState() => _CookModeScreenState();
}

class _CookModeScreenState extends ConsumerState<CookModeScreen> {
  /// Kept once loaded: a recipe corrected or withdrawn must not vanish in the middle of cooking.
  Recipe? _recipe;

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(recipeProvider(widget.recipeId));
    final recipe = _recipe ??= value.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(typeset(recipe?.titreIn(context.lang) ?? '')),
        actions: [
          // Checking a quantity must not mean leaving: going back would drop the running timers.
          if (recipe != null && recipe.ingredients.isNotEmpty)
            IconButton(
              tooltip: context.t('Ingrédients', 'Ingredients'),
              icon: const Icon(Icons.list_alt),
              onPressed: () {
                ref.read(analyticsProvider).log('cuisson_ingredients_vus');
                showCookIngredients(
                  context,
                  recipe,
                  servings: cookServings(ref.read(cookingProvider), recipe, widget.servings),
                );
              },
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: PageBody(
        child: recipe != null && recipe.etapes.isNotEmpty
            ? _Cooking(recipe, servings: widget.servings)
            : AsyncView(
                value: value,
                onRetry: () => ref.invalidate(recipeProvider(widget.recipeId)),
                builder: (_) => const RecipeGone(),
              ),
      ),
    );
  }
}

/// The portions of the dish in progress, then those of the link, then the recipe's own.
int cookServings(CookingState cooking, Recipe recipe, int? asked) {
  final progress = cooking.progress;
  final saved = progress?.recipeId == recipe.id ? progress?.servings : null;
  return (asked ?? saved ?? recipe.portionsDeBase).clamp(1, 50);
}

class _Cooking extends ConsumerStatefulWidget {
  const _Cooking(this.recipe, {this.servings});

  final Recipe recipe;
  final int? servings;

  @override
  ConsumerState<_Cooking> createState() => _CookingState();
}

class _CookingState extends ConsumerState<_Cooking> {
  /// Questions already asked: closing the sheet keeps the thread.
  final _asked = <AgentExchange>[];

  /// Set once the dish is ready, to come back to its last step.
  CookingProgress? _finished;

  /// Each new step is read aloud once the person asks for it, until they stop it.
  bool _readAloud = false;

  /// The microphone opens for a few seconds after each step is read, never all the time.
  bool _voice = false;
  bool _listening = false;
  String? _voiceProblem;

  /// Said once: this timer rings only with the app open.
  bool _warned = false;

  /// Grows with each thing said: an older reading that ends must not open the microphone.
  int _said = 0;

  late final Speaker _speaker;
  late final Dictation _dictation;
  late final AppLifecycleListener _lifecycle;

  /// Kept to switch the screen back to normal in dispose, when ref can no longer be read.
  late final ScreenAwake _awake;

  CookingController get _cooking => ref.read(cookingProvider.notifier);

  Recipe get _recipe => widget.recipe;

  int get _index {
    final progress = ref.read(cookingProvider).progress;
    return progress?.recipeId == _recipe.id ? progress!.step.clamp(0, _recipe.etapes.length - 1) : 0;
  }

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('cuisson_commencee', {'recette': _recipe.id});
    _awake = ref.read(screenAwakeProvider)..keepOn(true);
    _speaker = ref.read(speakerProvider);
    _dictation = ref.read(dictationProvider);
    _lifecycle = AppLifecycleListener(onHide: _stopListening);
    // After this frame: a provider can't change while the page is being built.
    Future.microtask(() {
      if (mounted) _cooking.open(_recipe, servings: widget.servings);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _awake.keepOn(false);
    _said++;
    _speaker.stop();
    if (_voice) _dictation.stop();
    super.dispose();
  }

  int get _servings => cookServings(ref.read(cookingProvider), _recipe, widget.servings);

  double get _factor => _servings / _recipe.portionsDeBase;

  Future<void> _start(int step, int seconds, {bool asked = false}) async {
    final allowed = await _cooking.start(step: step, seconds: seconds, asked: asked);
    if (!allowed && mounted && !_warned) {
      _warned = true;
      showMessage(
        context,
        context.t(
          'Le minuteur ne sonne qu’avec l’app ouverte. Pour changer ça, autorise les alarmes dans les réglages.',
          'The timer only rings with the app open. To change this, allow alarms in Settings.',
        ),
      );
    }
  }

  void _go(int index) {
    if (index < 0) return;
    _stopListening();
    // Signed in again, or another dish opened since: this one is the dish in progress.
    if (ref.read(cookingProvider).progress?.recipeId != _recipe.id) _cooking.open(_recipe, servings: widget.servings);
    if (index >= _recipe.etapes.length) {
      ref.read(analyticsProvider).log('cuisson_terminee', {'recette': _recipe.id});
      HapticFeedback.mediumImpact();
      _said++;
      _speaker.stop();
      // On the table: the screen may sleep again.
      _awake.keepOn(false);
      final progress = ref.read(cookingProvider).progress;
      final now = ref.read(clockProvider)();
      final sessionId = '${_recipe.id}_${(progress?.at ?? now).millisecondsSinceEpoch}';
      final uid = ref.read(currentUidProvider);
      unawaited(
        ref
            .read(cookHistoryRepositoryProvider)
            .record(
              uid,
              CookHistoryEntry(
                id: sessionId,
                recetteId: _recipe.id,
                titre: _recipe.titreIn(context.lang),
                cuisineId: _recipe.cuisineId,
                photo: _recipe.photo,
                portions: _servings,
                cuisineeLe: now,
              ),
            )
            .catchError((Object e) => debugPrint('[historique] $e')),
      );
      setState(() => _finished = progress);
      return _cooking.finish();
    }
    ref.read(analyticsProvider).log('cuisson_etape', {'etape': index + 1});
    HapticFeedback.selectionClick();
    _cooking.goTo(index);
    if (_readAloud) _speakStep();
  }

  void _reopen() {
    _awake.keepOn(true);
    _cooking.reopen(_finished!);
    setState(() => _finished = null);
  }

  Future<void> _speakStep() async {
    final index = _index;
    final step = _recipe.etapes[index];
    // A step with no English yet is French, and is read by a French voice.
    final lang = step.langIn(context.lang);
    final names = ref.read(ingredientsByIdProvider).value;
    final uses = names == null ? null : stepIngredients(_recipe, names);
    final amounts = [
      for (final item in uses?[index] ?? const <RecipeIngredient>[])
        '${names![item.ingredientId]!.nomIn(lang)}, ${quantityHere(uses!, item, _factor, lang)}',
    ];
    final turn = ++_said;
    await _speaker.speak(
      [
        lang.t('Étape ${index + 1}.', 'Step ${index + 1}.'),
        spokenStep(step.textIn(context.lang, _factor), lang),
        // The amounts are on the screen, which is on the other side of the worktop.
        if (amounts.isNotEmpty) spokenStep('${lang.t('Il te faut', 'You need')} : ${amounts.join(' ; ')}.', lang),
      ].join(' '),
      lang,
    );
    if (mounted && turn == _said && _voice) await _listen();
  }

  void _toggleReadAloud() {
    setState(() => _readAloud = !_readAloud);
    ref.read(analyticsProvider).log('lecture_voix', {'actif': _readAloud ? 1 : 0});
    if (_readAloud) {
      _speakStep();
    } else {
      _said++;
      _speaker.stop();
      _stopListening();
    }
  }

  void _stopListening() {
    if (!_listening) return;
    _dictation.stop();
    if (mounted) setState(() => _listening = false);
  }

  Future<void> _listen() async {
    if (_listening) return _stopListening();
    _said++;
    await _speaker.stop();
    if (!mounted) return;
    setState(() {
      _voice = true;
      _listening = true;
      _voiceProblem = null;
    });
    final started = await _dictation.start(
      lang: context.lang,
      onWords: (words, done) {
        if (!mounted || !_listening) return;
        final command = VoiceCommand.of(words);
        if (command == null && !done) return;
        _dictation.stop();
        setState(() {
          _listening = false;
          _voiceProblem = command == null && words.trim().isNotEmpty
              ? context.t('Pas compris. Touche pour réessayer.', 'Didn’t catch that. Tap to try again.')
              : null;
        });
        if (command != null) _obey(command);
      },
    );
    if (!mounted) return _dictation.stop();
    if (!started) {
      setState(() {
        _listening = false;
        _voice = false;
        _voiceProblem = context.t(
          'Le micro n’est pas disponible. Autorise-le dans les réglages.',
          'The microphone isn’t available. Allow it in Settings.',
        );
      });
    }
  }

  void _obey(VoiceCommand command) {
    ref.read(analyticsProvider).log('commande_voix', {'commande': command.name});
    switch (command) {
      case VoiceCommand.next:
        _go(_index + 1);
      case VoiceCommand.back:
        _go(_index - 1);
      case VoiceCommand.repeat:
        _speakStep();
      case VoiceCommand.timer:
        final seconds = _recipe.etapes[_index].minuteur ?? 0;
        if (seconds <= 0) {
          setState(() => _voiceProblem = context.t('Pas de minuteur à cette étape.', 'No timer for this step.'));
        } else if (!_hasTimer(_index)) {
          _start(_index, seconds);
          final lang = context.lang;
          _said++;
          _speaker.speak(lang.t('Minuteur lancé.', 'Timer started.'), lang);
        }
      case VoiceCommand.stop:
        // What rings first; then the voice.
        final ringing = ref.read(cookingProvider).timers.where((t) => t.rang).toList();
        if (ringing.isEmpty) _toggleReadAloud();
        for (final t in ringing) {
          _cooking.stop(t.id);
        }
    }
  }

  bool _hasTimer(int step) =>
      ref.read(cookingProvider).timers.any((t) => t.recipeId == _recipe.id && t.step == step && !t.asked);

  /// Read aloud, voice and questions: useful at any step.
  Widget _helpers() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      if (_readAloud)
        Semantics(
          liveRegion: true,
          child: _QuietButton(
            onPressed: _listen,
            icon: _listening ? Icons.mic : Icons.mic_none,
            strong: _listening,
            label:
                _voiceProblem ??
                (_listening
                    ? context.t('Dis « suivant », « répète » ou « minuteur »', 'Say “next”, “repeat” or “timer”')
                    : context.t('Commander à la voix', 'Use your voice')),
          ),
        ),
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: _QuietButton(
              onPressed: _toggleReadAloud,
              icon: _readAloud ? Icons.volume_off_outlined : Icons.volume_up_outlined,
              label: _readAloud ? context.t('Arrêter', 'Stop') : context.t('Lire', 'Read aloud'),
            ),
          ),
          if (ref.watch(agentEnabledProvider))
            Expanded(
              child: _QuietButton(
                onPressed: () {
                  _said++;
                  _speaker.stop();
                  _stopListening();
                  showAskAgent(
                    context,
                    recipe: widget.recipe,
                    step: _index,
                    onGoToStep: _go,
                    onStartTimer: (step, seconds) => _start(step ?? _index, seconds, asked: true),
                    servings: _servings,
                    history: _asked,
                  );
                },
                icon: Icons.forum_outlined,
                label: context.t('Question', 'Question'),
              ),
            ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (_finished != null) return _Finished(_recipe, onBack: _reopen);
    final cooking = ref.watch(cookingProvider);
    final theme = Theme.of(context);
    final steps = _recipe.etapes;
    final step = steps[_index];
    final running = _hasTimer(_index);
    final ready = cooking.progress?.ready.length ?? 0;
    final last = _index == steps.length - 1;
    // People who ask the system for less motion get instant changes.
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    // In very large text, only the timers and the next step stay in place: the step needs the room.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final back = _index == 0
        ? null
        : OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(64, 64)),
            onPressed: () => _go(_index - 1),
            child: Text(context.t('Retour', 'Back')),
          );
    final forward = FilledButton(
      onPressed: () => _go(_index + 1),
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 64),
        backgroundColor: last ? context.palette.mango : null,
        foregroundColor: last ? context.palette.onMango : null,
      ),
      child: Text(last ? context.t('C’est prêt', 'It’s ready') : context.t('Étape suivante', 'Next step')),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: (_index + 1) / steps.length),
              duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              builder: (_, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 6,
                semanticsLabel: context.t('Avancement', 'Progress'),
              ),
            ),
          ),
        ),
        if (cooking.timers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TimerBars(recipe: _recipe, factor: _factor, step: _index, onGoToStep: _go),
          ),
        Expanded(
          child: AnimatedSwitcher(
            duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(animation),
                child: child,
              ),
            ),
            // The step starts at the top, like a page: centred, it floated above an empty space.
            layoutBuilder: (current, previous) =>
                Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
            child: KeyedSubtree(
              key: ValueKey(_index),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 20,
                  children: [
                    Text(
                      context.t('Étape ${_index + 1} sur ${steps.length}', 'Step ${_index + 1} of ${steps.length}'),
                      style: theme.textTheme.labelLarge?.copyWith(color: context.palette.leaf),
                    ),
                    // Before the pan is hot, not after.
                    if (_index == 0 && _recipe.ingredients.isNotEmpty)
                      _QuietButton(
                        onPressed: () => showCookIngredients(context, _recipe, servings: _servings),
                        icon: ready >= _recipe.ingredients.length ? Icons.check : Icons.checklist,
                        label: ready >= _recipe.ingredients.length
                            ? context.t('Tout est sorti', 'Everything is out')
                            : ready > 0
                            ? context.t(
                                'Ingrédients sortis : $ready sur ${_recipe.ingredients.length}',
                                'Ingredients out: $ready of ${_recipe.ingredients.length}',
                              )
                            : context.t('Tout sortir d’abord', 'Take everything out first'),
                      ),
                    Text(
                      typeset(step.textIn(context.lang, _factor)),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontSize: 26,
                        height: 1.3,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (step.minuteur case final seconds? when !running && seconds > 0)
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: context.palette.mangoSoft,
                          foregroundColor: context.palette.mangoInk,
                          minimumSize: const Size(0, 64),
                        ),
                        onPressed: () => _start(_index, seconds),
                        icon: const Icon(Icons.timer_outlined),
                        label: Text(
                          context.t(
                            'Lancer ${formatCountdown(Duration(seconds: seconds))}',
                            'Start ${formatCountdown(Duration(seconds: seconds))}',
                          ),
                        ),
                      ),
                    StepIngredients(recipe: _recipe, step: _index, factor: _factor),
                    // « Meanwhile, cook the rice » is read while the sauce simmers, not once it is done.
                    if (!last)
                      Text(
                        context.t(
                          'Ensuite : ${typeset(steps[_index + 1].textIn(context.lang, _factor))}',
                          'Next: ${typeset(steps[_index + 1].textIn(context.lang, _factor))}',
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.muted),
                      ),
                    if (large) _helpers(),
                    ReportButton(recipe: widget.recipe, etape: _index),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (!large) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: _helpers()),
        BottomAction(
          child: large
              // Side by side, two words of this size leave no width to either.
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [forward, ?back])
              : Row(
                  spacing: 12,
                  children: [
                    ?back,
                    Expanded(child: forward),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Useful at any step, never louder than « next step ».
class _QuietButton extends StatelessWidget {
  const _QuietButton({required this.onPressed, required this.icon, required this.label, this.strong = false});

  final VoidCallback onPressed;
  final IconData icon;
  final String label;

  /// Something is happening: the microphone is open.
  final bool strong;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 56),
      backgroundColor: strong ? context.palette.mangoSoft : context.palette.sunken,
      foregroundColor: strong ? context.palette.mangoInk : context.palette.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    onPressed: onPressed,
    icon: Icon(icon, size: context.iconSize(20)),
    label: Text(label),
  );
}

/// Offers to remove what was used. Nothing is ticked in advance: a bag of rice is rarely finished.
class _Finished extends ConsumerStatefulWidget {
  const _Finished(this.recipe, {required this.onBack});

  final Recipe recipe;

  /// « It's ready » was tapped too early.
  final VoidCallback onBack;

  @override
  ConsumerState<_Finished> createState() => _FinishedState();
}

class _FinishedState extends ConsumerState<_Finished> {
  final _used = <String>{};
  bool _busy = false;

  Future<void> _done() async {
    setState(() => _busy = true);
    try {
      if (_used.isNotEmpty) {
        await ref.read(kitchenRepositoryProvider).updateArticles(ref.read(currentUidProvider), remove: _used);
        ref.read(analyticsProvider).log('articles_consommes', {'nb': _used.length});
      }
      if (!mounted) return;
      ref.read(cookingProvider.notifier).stopAll(widget.recipe.id);
      context.go('/');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showMessage(context, failureText(context, error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = ref.watch(ingredientsByIdProvider).value ?? const {};
    final owned = ref.watch(kitchenProvider).value?.articles.keys.toSet() ?? const <String>{};
    final items = widget.recipe.ingredients.map((i) => i.ingredientId).where(owned.contains).toList();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: TimerBars()),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            children: [
              if (widget.recipe.photo case final photo?) ...[
                DishPhoto(photo: photo, aspectRatio: 4 / 3, radius: 12),
                const SizedBox(height: 20),
              ],
              Text(context.t('Bon appétit !', 'Enjoy your meal!'), style: theme.textTheme.headlineMedium),
              if (items.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  context.t(
                    'Coche ce que tu as fini : je le retire de ta cuisine.',
                    'Check what you used up: it leaves your kitchen.',
                  ),
                  style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.muted),
                ),
                const SizedBox(height: 20),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (index, id) in items.indexed) ...[
                        if (index > 0) const Divider(indent: 16),
                        CheckboxListTile(
                          title: Text(names[id]?.nomIn(context.lang) ?? id),
                          value: _used.contains(id),
                          onChanged: (on) => setState(() => on! ? _used.add(id) : _used.remove(id)),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (widget.recipe.validee) ...[const SizedBox(height: 28), RateRecipe(recipeId: widget.recipe.id)],
            ],
          ),
        ),
        BottomAction(
          child: Row(
            spacing: 12,
            children: [
              OutlinedButton(onPressed: _busy ? null : widget.onBack, child: Text(context.t('Retour', 'Back'))),
              Expanded(
                child: FilledButton(onPressed: _busy ? null : _done, child: Text(context.t('Terminer', 'Done'))),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
