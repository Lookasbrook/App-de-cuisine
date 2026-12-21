import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/analytics/analytics.dart';
import '../../../../core/failure.dart';
import '../../../../core/widgets/async_view.dart';
import '../../../cuisine_choice/data/cuisine_repository.dart';
import '../../../report/data/report_repository.dart';
import '../../managed_cuisines.dart';
import '../../recipe_editor/ui/ressource_screen.dart';

class ReviewQueueScreen extends ConsumerWidget {
  const ReviewQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Signalements')),
    body: PageBody(
      maxWidth: 800,
      child: AsyncView(
        value: ref.watch(managedCuisinesProvider),
        onRetry: () => ref.invalidate(cuisinesProvider),
        builder: (managed) {
          final cuisine = ref.currentCuisine(managed);
          if (cuisine == null) {
            return const MessageView(icon: Icons.flag_outlined, message: "Aucune cuisine ne t'est encore confiée.");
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
                      return const MessageView(icon: Icons.flag_outlined, message: 'Aucun signalement.');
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
  Widget build(BuildContext context, WidgetRef ref) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            [
              report.recetteTitre,
              if (report.etape != null) 'étape ${report.etape! + 1}',
              if (report.resolu) 'réglé',
            ].join(', '),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(report.message),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => context.push('/ressource/recette/${report.recetteId}'),
                child: const Text('Ouvrir la recette'),
              ),
              TextButton(
                onPressed: () async {
                  try {
                    await ref.read(reportRepositoryProvider).setResolved(report.id, resolved: !report.resolu);
                    if (!report.resolu) ref.read(analyticsProvider).log('signalement_resolu');
                  } catch (error) {
                    if (context.mounted) showMessage(context, Failure.from(error).message);
                  }
                },
                child: Text(report.resolu ? 'Rouvrir' : 'Marquer comme réglé'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
