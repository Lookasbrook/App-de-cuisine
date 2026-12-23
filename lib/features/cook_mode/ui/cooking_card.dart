import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../cooking.dart';
import 'timer_bars.dart';

/// On the home page while a dish is on the stove: back to its step in one tap, with its timers in sight.
class CookingCard extends ConsumerWidget {
  const CookingCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cooking = ref.watch(cookingProvider);
    final progress = cooking.progress;
    if (progress == null && cooking.timers.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (progress != null)
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  ref.read(analyticsProvider).log('cuisson_reprise', {'etape': progress.step + 1});
                  context.push('/recette/${progress.recipeId}/cuisiner');
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
                  child: Row(
                    spacing: 14,
                    children: [
                      Icon(Icons.soup_kitchen_outlined, color: context.palette.leaf),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              context.t(
                                'Reprendre à l’étape ${progress.step + 1}',
                                'Resume at step ${progress.step + 1}',
                              ),
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(
                              progress.title,
                              style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: context.t('Ne plus cuisiner ce plat', 'Stop cooking this dish'),
                        icon: const Icon(Icons.close),
                        color: context.palette.muted,
                        onPressed: () => _close(context, ref),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const TimerBars(),
        ],
      ),
    );
  }

  Future<void> _close(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(cookingProvider.notifier);
    final cooking = ref.read(cookingProvider);
    final running = cooking.timers.any((t) => t.recipeId == cooking.progress?.recipeId && !t.rang);
    if (running) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.t('Un minuteur tourne encore', 'A timer is still running')),
          content: Text(context.t('Il ne sonnera plus.', 'It won’t ring any more.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Garder', 'Keep'))),
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(context.t('Arrêter', 'Stop'))),
          ],
        ),
      );
      if (yes != true) return;
    }
    controller.close();
  }
}
