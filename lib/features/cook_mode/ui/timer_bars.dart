import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/clock.dart';
import '../../recipe/domain/recipe.dart';
import '../cooking.dart';
import '../domain/cooking.dart';

String formatCountdown(Duration left) {
  // Rounded up: "0:00" only shows when the time is really over.
  final total = (left.inMilliseconds / 1000).ceil();
  String two(int n) => n.toString().padLeft(2, '0');
  final (hours, minutes, seconds) = (total ~/ 3600, total ~/ 60 % 60, total % 60);
  return hours > 0 ? '$hours:${two(minutes)}:${two(seconds)}' : '$minutes:${two(seconds)}';
}

/// Every timer still running or waiting to be stopped, readable from the other side of the worktop.
class TimerBars extends ConsumerStatefulWidget {
  const TimerBars({super.key, this.recipe, this.factor = 1, this.step, this.onGoToStep});

  /// The recipe on screen, whose steps can be named and opened.
  final Recipe? recipe;
  final double factor;
  final int? step;
  final void Function(int step)? onGoToStep;

  @override
  ConsumerState<TimerBars> createState() => _TimerBarsState();
}

class _TimerBarsState extends ConsumerState<TimerBars> {
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final timers = ref.watch(cookingProvider.select((s) => s.timers));
    if (timers.isEmpty) {
      _ticker?.cancel();
      _ticker = null;
      return const SizedBox.shrink();
    }
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    return ConstrainedBox(
      // Three timers in large text must leave room for the step.
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
      child: SingleChildScrollView(
        child: Column(spacing: 8, mainAxisSize: MainAxisSize.min, children: [for (final timer in timers) _bar(timer)]),
      ),
    );
  }

  Future<void> _stop(CookTimer timer) async {
    // Read before the wait: the bar may be gone after it.
    final cooking = ref.read(cookingProvider.notifier);
    if (!timer.rang) {
      final left = timer.end.difference(ref.read(clockProvider)());
      // A wet finger on the cross must not lose a pot that is still cooking.
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.t('Arrêter ce minuteur ?', 'Stop this timer?')),
          content: Text(
            context.t(
              'Étape ${timer.step + 1} : il reste ${formatCountdown(left)}.',
              'Step ${timer.step + 1}: ${formatCountdown(left)} left.',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Garder', 'Keep'))),
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(context.t('Arrêter', 'Stop'))),
          ],
        ),
      );
      if (yes != true) return;
    }
    cooking.stop(timer.id);
  }

  Widget _bar(CookTimer timer) {
    final theme = Theme.of(context);
    final p = context.palette;
    final now = ref.read(clockProvider)();
    final left = timer.end.difference(now);
    final done = left <= Duration.zero;
    final ink = done ? p.onMango : p.onHero;
    final n = timer.step + 1;
    final here = widget.recipe?.id == timer.recipeId;
    final late = now.difference(timer.end);
    final about = done && late.inSeconds >= 60
        ? context.t('Sonné il y a ${late.inMinutes} min', 'Rang ${late.inMinutes} min ago')
        : here && timer.step < widget.recipe!.etapes.length
        ? typeset(widget.recipe!.etapes[timer.step].textIn(context.lang, widget.factor))
        : timer.title;
    final canOpen = here && widget.onGoToStep != null && timer.step != widget.step;
    // The whole bar stops the ringing, with the back of a finger; otherwise it leads to its step.
    final onTap = done ? () => _stop(timer) : (canOpen ? () => widget.onGoToStep!(timer.step) : null);
    final text = Semantics(
      liveRegion: done,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            done
                ? context.t('Étape $n : c’est l’heure !', 'Step $n: time’s up!')
                : context.t('Étape $n : ${formatCountdown(left)}', 'Step $n: ${formatCountdown(left)}'),
            style: theme.textTheme.titleLarge?.copyWith(color: ink, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          Text(
            about,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(color: ink.withValues(alpha: 0.85)),
          ),
        ],
      ),
    );
    final actions = [
      TextButton(
        style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(56, 56)),
        onPressed: () => ref.read(cookingProvider.notifier).addMinute(timer.id),
        child: Text('+1 min', semanticsLabel: context.t('Une minute de plus, étape $n', 'One more minute, step $n')),
      ),
      IconButton(
        style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
        tooltip: context.t('Arrêter le minuteur de l’étape $n', 'Stop the step $n timer'),
        color: ink,
        onPressed: () => _stop(timer),
        icon: const Icon(Icons.close),
      ),
    ];
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Material(
      color: done ? p.mango : p.hero,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
          child: large
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    text,
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: text),
                    ...actions,
                  ],
                ),
        ),
      ),
    );
  }
}
