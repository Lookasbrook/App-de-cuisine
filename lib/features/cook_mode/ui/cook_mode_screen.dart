import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/chime.dart';
import '../../../core/clock.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../auth/auth_providers.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../recipe/data/recipe_repository.dart';
import '../../recipe/domain/recipe.dart';
import '../../recipe/ui/recipe_screen.dart';
import '../../report/ui/report_sheet.dart';

class CookModeScreen extends ConsumerStatefulWidget {
  const CookModeScreen({super.key, required this.recipeId});

  final String recipeId;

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
      appBar: AppBar(title: Text(recipe?.titre ?? '')),
      body: PageBody(
        child: recipe != null && recipe.etapes.isNotEmpty
            ? _Cooking(recipe)
            : AsyncView(
                value: value,
                onRetry: () => ref.invalidate(recipeProvider(widget.recipeId)),
                builder: (_) => const RecipeGone(),
              ),
      ),
    );
  }
}

/// Stores when it ends, not how much is left: stays right when the app was in the background.
class _RunningTimer {
  _RunningTimer(this.step, this.end);

  final int step;
  final DateTime end;
  bool rang = false;
}

class _Cooking extends ConsumerStatefulWidget {
  const _Cooking(this.recipe);

  final Recipe recipe;

  @override
  ConsumerState<_Cooking> createState() => _CookingState();
}

class _CookingState extends ConsumerState<_Cooking> {
  int _index = 0;
  bool _finished = false;
  final _timers = <_RunningTimer>[];
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('cuisson_commencee', {'recette': widget.recipe.id});
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  DateTime get _now => ref.read(clockProvider)();

  void _start(int step, int seconds) {
    ref.read(analyticsProvider).log('minuteur_lance');
    setState(() => _timers.add(_RunningTimer(step, _now.add(Duration(seconds: seconds)))));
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
      return setState(() => _finished = true);
    }
    ref.read(analyticsProvider).log('cuisson_etape', {'etape': index + 1});
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    if (_finished) return _Finished(widget.recipe);
    final theme = Theme.of(context);
    final steps = widget.recipe.etapes;
    final step = steps[_index];
    final running = _timers.any((t) => t.step == _index);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(value: (_index + 1) / steps.length, semanticsLabel: 'Avancement'),
        for (final timer in _timers) _timerBar(timer),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Text('Étape ${_index + 1} sur ${steps.length}', style: theme.textTheme.titleMedium),
                Text(step.texte, style: theme.textTheme.headlineSmall?.copyWith(height: 1.4)),
                if (step.minuteur case final seconds? when !running)
                  OutlinedButton.icon(
                    onPressed: () => _start(_index, seconds),
                    icon: const Icon(Icons.timer_outlined),
                    label: Text('Lancer ${formatCountdown(Duration(seconds: seconds))}'),
                  ),
                ReportButton(recipe: widget.recipe, etape: _index),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            spacing: 12,
            children: [
              if (_index > 0) OutlinedButton(onPressed: () => _go(_index - 1), child: const Text('Retour')),
              Expanded(
                child: FilledButton(
                  onPressed: () => _go(_index + 1),
                  child: Text(_index == steps.length - 1 ? 'C’est prêt' : 'Étape suivante'),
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
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: done ? scheme.secondary : scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: done,
                child: Text(
                  done
                      ? 'Étape ${timer.step + 1} : c’est l’heure !'
                      : 'Étape ${timer.step + 1} : ${formatCountdown(left)}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Arrêter le minuteur de l’étape ${timer.step + 1}',
              onPressed: () => setState(() => _timers.remove(timer)),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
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
      showMessage(context, Failure.from(error).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = ref.watch(ingredientsByIdProvider).value ?? const {};
    final owned = ref.watch(kitchenProvider).value?.articles.keys.toSet() ?? const <String>{};
    final items = widget.recipe.ingredients.map((i) => i.ingredientId).where(owned.contains).toList();
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('Bon appétit !', style: Theme.of(context).textTheme.headlineMedium),
              if (items.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Coche ce que tu as fini : je le retire de ta cuisine.'),
                for (final id in items)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(names[id]?.nom ?? id),
                    value: _used.contains(id),
                    onChanged: (on) => setState(() => on! ? _used.add(id) : _used.remove(id)),
                  ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _busy ? null : _done, child: const Text('Terminer')),
          ),
        ),
      ],
    );
  }
}
