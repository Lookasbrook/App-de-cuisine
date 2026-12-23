import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/clock.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/auth_providers.dart';
import '../../kitchen/domain/kitchen.dart';
import '../data/cook_history_repository.dart';
import '../domain/cook_history.dart';

/// Displays the user's past cooked dishes so they can track what they made and reopen any recipe in one tap.
class CookHistoryScreen extends ConsumerStatefulWidget {
  const CookHistoryScreen({super.key});

  @override
  ConsumerState<CookHistoryScreen> createState() => _CookHistoryScreenState();
}

class _CookHistoryScreenState extends ConsumerState<CookHistoryScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('historique_vu');
  }

  Future<void> _remove(CookHistoryEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Supprimer de l’historique ?', 'Remove from history?')),
        content: Text(
          context.t(
            '« ${entry.titre} » sera retiré de ton historique de préparation.',
            '“${entry.titre}” will be removed from your cooking history.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Annuler', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(context.t('Supprimer', 'Remove'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(cookHistoryRepositoryProvider).delete(ref.read(currentUidProvider), entry.id);
      ref.read(analyticsProvider).log('historique_supprime');
    } catch (error) {
      if (mounted) showMessage(context, failureText(context, error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(clockProvider)();
    final p = context.palette;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(context.t('Historique de préparation', 'Cooking history'))),
      body: PageBody(
        maxWidth: 640,
        child: AsyncView(
          value: ref.watch(cookHistoryProvider),
          onRetry: () => ref.invalidate(cookHistoryProvider),
          builder: (entries) => entries.isEmpty
              ? MessageView(
                  icon: Icons.history,
                  message: context.t(
                    'Tu n’as pas encore terminé de plat. Chaque recette cuisinée apparaîtra ici.',
                    'You haven’t finished a dish yet. Every recipe you cook will appear here.',
                  ),
                  actions: [
                    FilledButton(
                      onPressed: () => context.go('/'),
                      child: Text(context.t('Trouver un plat', 'Find a dish')),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final day = formatShortDay(formatDay(entry.cuisineeLe), today, context.lang);
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => context.push('/recette/${entry.recetteId}'),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            spacing: 14,
                            children: [
                              SizedBox(
                                width: 68,
                                child: DishPhoto(photo: entry.photo, aspectRatio: 1, radius: 12),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 4,
                                  children: [
                                    Text(entry.titre, style: theme.textTheme.titleMedium),
                                    Text(
                                      context.t(
                                        '$day · ${entry.portions} portion${entry.portions > 1 ? 's' : ''}',
                                        '$day · ${entry.portions} serving${entry.portions > 1 ? 's' : ''}',
                                      ),
                                      style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: context.t('Supprimer de l’historique', 'Remove from history'),
                                onPressed: () => _remove(entry),
                                icon: Icon(Icons.delete_outline, color: p.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
