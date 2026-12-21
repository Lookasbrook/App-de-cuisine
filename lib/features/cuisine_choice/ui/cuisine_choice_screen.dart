import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/widgets/async_view.dart';
import '../data/cuisine_repository.dart';

class CuisineChoiceScreen extends ConsumerWidget {
  const CuisineChoiceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void choose(String? id) {
      ref.read(analyticsProvider).log('cuisine_choisie', {'cuisine': id ?? 'surprise'});
      context.push(id == null ? '/plats' : '/plats?cuisine=$id');
    }

    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: PageBody(
        child: AsyncView(
          value: ref.watch(cuisinesProvider),
          onRetry: () => ref.invalidate(cuisinesProvider),
          builder: (all) {
            final cuisines = all.where((c) => c.actif).toList();
            if (cuisines.isEmpty) {
              return const MessageView(
                icon: Icons.public,
                message: "Aucune cuisine n'est prête pour l'instant. Reviens bientôt.",
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              children: [
                Text('Tu as envie de quoi ?', style: theme.textTheme.headlineMedium),
                const SizedBox(height: 6),
                Text(
                  'Choisis une cuisine. Je te montre les 3 plats les plus faisables avec ce que tu as.',
                  style: theme.textTheme.bodyLarge?.copyWith(color: Palette.muted),
                ),
                const SizedBox(height: 24),
                for (final cuisine in cuisines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _CuisineTile(flag: cuisine.drapeau, label: cuisine.nom, onTap: () => choose(cuisine.id)),
                  ),
                _SurpriseTile(onTap: () => choose(null)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CuisineTile extends StatelessWidget {
  const _CuisineTile({required this.flag, required this.label, required this.onTap});

  final String flag;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Row(
          spacing: 16,
          children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Palette.sunken, borderRadius: BorderRadius.circular(16)),
              child: ExcludeSemantics(child: Text(flag, style: const TextStyle(fontSize: 30))),
            ),
            Expanded(child: Text(label, style: Theme.of(context).textTheme.headlineSmall)),
            const Icon(Icons.arrow_forward, color: Palette.leaf),
          ],
        ),
      ),
    ),
  );
}

class _SurpriseTile extends StatelessWidget {
  const _SurpriseTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Palette.mangoSoft,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Row(
          spacing: 16,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: Palette.mango, borderRadius: BorderRadius.circular(16)),
              child: const Icon(Icons.casino_outlined, color: Palette.ink, size: 28),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text('Surprends-moi', style: Theme.of(context).textTheme.headlineSmall),
                  Text(
                    'Toutes les cuisines, le plus faisable d’abord',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Palette.mangoInk),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward, color: Palette.mangoInk),
          ],
        ),
      ),
    ),
  );
}
