import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/chime.dart';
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
import '../../ingredients/ui/ingredient_image.dart';
import '../../profile/profile_providers.dart';
import '../domain/step_ingredients.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../recipe/data/recipe_repository.dart';
import '../../recipe/domain/recipe.dart';
import '../../recipe/domain/step_text.dart';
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
              onPressed: () => _showIngredients(recipe),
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

  void _showIngredients(Recipe recipe) {
    ref.read(analyticsProvider).log('cuisson_ingredients_vus');
    final servings = (widget.servings ?? recipe.portionsDeBase).clamp(1, 50);
    final factor = servings / recipe.portionsDeBase;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final names = ref.watch(ingredientsByIdProvider).value ?? const {};
          final theme = Theme.of(context);
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                Text(context.t('Ingrédients', 'Ingredients'), style: theme.textTheme.titleLarge),
                Text(
                  context.t(
                    'Pour $servings portion${servings > 1 ? 's' : ''}',
                    'For $servings serving${servings > 1 ? 's' : ''}',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
                ),
                const SizedBox(height: 8),
                for (final item in recipe.ingredients)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: Text(
                            '${capitalize(names[item.ingredientId]?.nomIn(context.lang) ?? item.ingredientId.replaceAll('_', ' '))}'
                            '${item.optionnel ? context.t(' (optionnel)', ' (optional)') : ''}',
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                        Text(
                          formatQuantity(item.quantite * factor, item.unite, context.lang),
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: context.palette.leaf,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// What to have at hand for this step, seen at a glance with busy hands.
class _StepIngredients extends ConsumerWidget {
  const _StepIngredients({required this.recipe, required this.step, required this.factor});

  final Recipe recipe;
  final int step;
  final double factor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(ingredientsByIdProvider).value;
    if (names == null) return const SizedBox.shrink();
    final uses = stepIngredients(recipe, names);
    final food = ref.watch(foodProfileProvider);
    final here = uses[step];
    if (here.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    // The step names it, so it is never hidden without a word: it says why to be careful.
    Widget warning(String text) => Row(
      spacing: 6,
      children: [
        Icon(Icons.shield_outlined, size: context.iconSize(18), color: context.palette.chili),
        Expanded(
          child: Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.chili)),
        ),
      ],
    );
    return Column(
      children: [
        if (!food.known) warning(context.t('Allergies à vérifier', 'Allergies not checked')),
        for (final (index, item) in here.indexed) ...[
          if (index > 0) const Divider(indent: 60),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              spacing: 14,
              children: [
                IngredientImage(item.ingredientId, size: 46),
                Expanded(
                  // The quantity goes under the name when the text is large.
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      Text(names[item.ingredientId]!.nomIn(context.lang), style: theme.textTheme.titleMedium),
                      // Split between several steps, the total would be wrong for this one.
                      if (uses.where((s) => s.contains(item)).length == 1)
                        Text(
                          formatQuantity(item.quantite * factor, item.unite, context.lang),
                          style: theme.textTheme.titleMedium,
                        ),
                      if (food.known && names[item.ingredientId]!.unsafeFor(food))
                        warning(
                          item.optionnel
                              ? context.t('Tu l’évites : n’en mets pas', 'You avoid this: leave it out')
                              : context.t('Contient ce que tu évites', 'Contains what you avoid'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Stores when it ends, not how much is left: stays right when the app was in the background.
class _RunningTimer {
  _RunningTimer(this.step, this.end, {this.asked = false});

  /// Started from an answer: the step keeps its own button.
  final bool asked;

  final int step;
  final DateTime end;
  bool rang = false;
}

class _Cooking extends ConsumerStatefulWidget {
  const _Cooking(this.recipe, {this.servings});

  final Recipe recipe;
  final int? servings;

  @override
  ConsumerState<_Cooking> createState() => _CookingState();
}

class _CookingState extends ConsumerState<_Cooking> {
  int _index = 0;

  /// Questions already asked: closing the sheet keeps the thread.
  final _asked = <AgentExchange>[];
  bool _finished = false;

  /// Each new step is read aloud once the person asks for it, until they stop it.
  bool _readAloud = false;
  final _timers = <_RunningTimer>[];
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('cuisson_commencee', {'recette': widget.recipe.id});
    _awake = ref.read(screenAwakeProvider)..keepOn(true);
    _speaker = ref.read(speakerProvider);
  }

  late final Speaker _speaker;

  /// Kept to switch the screen back to normal in dispose, when ref can no longer be read.
  late final ScreenAwake _awake;

  @override
  void dispose() {
    _ticker?.cancel();
    _awake.keepOn(false);
    _speaker.stop();
    super.dispose();
  }

  double get _factor => (widget.servings ?? widget.recipe.portionsDeBase).clamp(1, 50) / widget.recipe.portionsDeBase;

  DateTime get _now => ref.read(clockProvider)();

  void _start(int step, int seconds, {bool asked = false}) {
    // The same button tapped twice, before the sheet closes: one timer.
    final end = _now.add(Duration(seconds: seconds));
    if (seconds <= 0 ||
        _timers.any((t) => t.step == step && t.asked == asked && t.end.difference(end).inSeconds.abs() < 3)) {
      return;
    }
    ref.read(analyticsProvider).log('minuteur_lance');
    setState(() => _timers.add(_RunningTimer(step, end, asked: asked)));
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    for (final timer in _timers) {
      if (!timer.rang && !_now.isBefore(timer.end)) {
        timer.rang = true;
        // The on-screen message remains if the sound fails.
        ref.read(chimeProvider).ring().ignore();
      }
    }
    if (_timers.every((t) => t.rang)) {
      _ticker?.cancel();
      _ticker = null;
    }
    setState(() {});
  }

  void _go(int index) {
    if (index >= widget.recipe.etapes.length) {
      ref.read(analyticsProvider).log('cuisson_terminee', {'recette': widget.recipe.id});
      HapticFeedback.mediumImpact();
      _speaker.stop();
      return setState(() => _finished = true);
    }
    ref.read(analyticsProvider).log('cuisson_etape', {'etape': index + 1});
    HapticFeedback.selectionClick();
    setState(() => _index = index);
    if (_readAloud) _speakStep();
  }

  void _speakStep() {
    final step = widget.recipe.etapes[_index];
    // A step with no English yet is French, and is read by a French voice.
    final lang = step.langIn(context.lang);
    _speaker.speak(
      lang.t('Étape ${_index + 1}. ', 'Step ${_index + 1}. ') + spokenStep(step.textIn(context.lang, _factor), lang),
      lang,
    );
  }

  void _toggleReadAloud() {
    setState(() => _readAloud = !_readAloud);
    ref.read(analyticsProvider).log('lecture_voix', {'actif': _readAloud ? 1 : 0});
    _readAloud ? _speakStep() : _speaker.stop();
  }

  @override
  Widget build(BuildContext context) {
    if (_finished) return _Finished(widget.recipe);
    final theme = Theme.of(context);
    final steps = widget.recipe.etapes;
    final step = steps[_index];
    final running = _timers.any((t) => t.step == _index && !t.asked);
    final last = _index == steps.length - 1;
    // People who ask the system for less motion get instant changes.
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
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
        if (_timers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(spacing: 8, children: [for (final timer in _timers) _timerBar(timer)]),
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
                          minimumSize: const Size(0, 56),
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
                    _StepIngredients(recipe: widget.recipe, step: _index, factor: _factor),
                    ReportButton(recipe: widget.recipe, etape: _index),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Row(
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
                      _speaker.stop();
                      showAskAgent(
                        context,
                        recipe: widget.recipe,
                        step: _index,
                        onGoToStep: _go,
                        onStartTimer: (step, seconds) => _start(step ?? _index, seconds, asked: true),
                        servings: widget.servings,
                        history: _asked,
                      );
                    },
                    icon: Icons.forum_outlined,
                    label: context.t('Question', 'Question'),
                  ),
                ),
            ],
          ),
        ),
        BottomAction(
          child: Row(
            spacing: 12,
            children: [
              if (_index > 0)
                OutlinedButton(onPressed: () => _go(_index - 1), child: Text(context.t('Retour', 'Back'))),
              Expanded(
                child: FilledButton(
                  onPressed: () => _go(_index + 1),
                  style: last
                      ? FilledButton.styleFrom(
                          backgroundColor: context.palette.mango,
                          foregroundColor: context.palette.onMango,
                        )
                      : null,
                  child: Text(last ? context.t('C’est prêt', 'It’s ready') : context.t('Étape suivante', 'Next step')),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _timerBar(_RunningTimer timer) {
    final left = timer.end.difference(_now);
    final done = left <= Duration.zero;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.only(left: 16),
      decoration: BoxDecoration(
        color: done ? context.palette.mango : context.palette.hero,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        spacing: 12,
        children: [
          Icon(
            done ? Icons.notifications_active : Icons.timer_outlined,
            color: done ? context.palette.onMango : context.palette.onHero,
          ),
          Expanded(
            child: Semantics(
              liveRegion: done,
              child: Text(
                done
                    ? context.t('Étape ${timer.step + 1} : c’est l’heure !', 'Step ${timer.step + 1}: time’s up!')
                    : context.t(
                        'Étape ${timer.step + 1} : ${formatCountdown(left)}',
                        'Step ${timer.step + 1}: ${formatCountdown(left)}',
                      ),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: done ? context.palette.onMango : context.palette.onHero,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: context.t(
              'Arrêter le minuteur de l’étape ${timer.step + 1}',
              'Stop the step ${timer.step + 1} timer',
            ),
            color: done ? context.palette.onMango : context.palette.onHero,
            onPressed: () => setState(() => _timers.remove(timer)),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

/// Useful at any step, never louder than « next step ».
class _QuietButton extends StatelessWidget {
  const _QuietButton({required this.onPressed, required this.icon, required this.label});

  final VoidCallback onPressed;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 48),
      backgroundColor: context.palette.sunken,
      foregroundColor: context.palette.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    onPressed: onPressed,
    icon: Icon(icon, size: context.iconSize(20)),
    label: Text(label),
  );
}

String formatCountdown(Duration left) {
  // Rounded up: "0:00" only shows when the time is really over.
  final total = (left.inMilliseconds / 1000).ceil();
  String two(int n) => n.toString().padLeft(2, '0');
  final (hours, minutes, seconds) = (total ~/ 3600, total ~/ 60 % 60, total % 60);
  return hours > 0 ? '$hours:${two(minutes)}:${two(seconds)}' : '$minutes:${two(seconds)}';
}

/// Offers to remove what was used. Nothing is ticked in advance: a bag of rice is rarely finished.
class _Finished extends ConsumerStatefulWidget {
  const _Finished(this.recipe);

  final Recipe recipe;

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
      if (mounted) context.go('/');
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
            ],
          ),
        ),
        BottomAction(
          child: FilledButton(onPressed: _busy ? null : _done, child: Text(context.t('Terminer', 'Done'))),
        ),
      ],
    );
  }
}
