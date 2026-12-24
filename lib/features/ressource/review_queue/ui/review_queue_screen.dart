import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme.dart';
import '../../../../core/analytics/analytics.dart';
import '../../../../core/failure.dart';
import '../../../../core/widgets/ui.dart';
import '../../../../core/widgets/async_view.dart';
import '../../../cuisine_choice/data/cuisine_repository.dart';
import '../../../report/data/report_repository.dart';
import '../../managed_cuisines.dart';
import '../../recipe_editor/ui/ressource_screen.dart';
import '../../../../app/l10n/lang.dart';

class ReviewQueueScreen extends ConsumerWidget {
  const ReviewQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text(context.t('Signalements', 'Reports'))),
    body: PageBody(
      maxWidth: 800,
      child: AsyncView(
        value: ref.watch(managedCuisinesProvider),
        onRetry: () => ref.invalidate(cuisinesProvider),
        builder: (managed) {
          final cuisine = ref.currentCuisine(managed);
          if (cuisine == null) {
            return MessageView(
              icon: Icons.flag_outlined,
              message: context.t('Aucune cuisine ne t’est encore confiée.', 'No cuisine has been given to you yet.'),
            );
          }
          final provider = cuisineReportsProvider(cuisine.id);
          return Column(
            children: [
              CuisineSelector(managed: managed, selected: cuisine),
              Expanded(
                child: AsyncView(
                  value: ref.watch(provider),
                  onRetry: () => ref.invalidate(provider),
                  builder: (reports) {
                    if (reports.isEmpty) {
                      return MessageView(
                        icon: Icons.flag_outlined,
                        message: context.t('Aucun signalement.', 'No reports.'),
                      );
                    }
                    final sorted = [...reports.where((r) => !r.resolu), ...reports.where((r) => r.resolu)];
                    return ListView(
                      padding: const EdgeInsets.all(16),
                      children: [for (final report in sorted) _ReportCard(report)],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard(this.report);

  final Report report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final done = report.resolu;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: done ? context.palette.sunken : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(
                      report.etape == null
                          ? report.recetteTitre
                          : context.t(
                              '${report.recetteTitre}, étape ${report.etape! + 1}',
                              '${report.recetteTitre}, step ${report.etape! + 1}',
                            ),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  MetaPill(
                    icon: done ? Icons.check : Icons.flag_outlined,
                    tone: done ? PillTone.good : PillTone.urgent,
                    label: done ? context.t('Réglé', 'Fixed') : context.t('À regarder', 'To look at'),
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: done ? context.palette.card : context.palette.ground,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(context.t('« ${report.message} »', '“${report.message}”'), style: theme.textTheme.bodyLarge),
            ),
            Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () => context.push('/ressource/recette/${report.recetteId}'),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(context.t('Corriger', 'Fix')),
                ),
                TextButton.icon(
                  onPressed: () async {
                    try {
                      await ref.read(reportRepositoryProvider).setResolved(report.id, resolved: !done);
                      if (!done) ref.read(analyticsProvider).log('signalement_resolu');
                    } catch (error) {
                      if (context.mounted) showMessage(context, failureText(context, error));
                    }
                  },
                  icon: Icon(done ? Icons.undo : Icons.check_circle_outline),
                  label: Text(
                    done ? context.t('Rouvrir', 'Reopen') : context.t('Marquer comme réglé', 'Mark as fixed'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
