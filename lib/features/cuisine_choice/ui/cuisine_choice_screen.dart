import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/ui.dart';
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
              return MessageView(
                icon: Icons.public,
                message: context.t(
                  'Aucune cuisine n’est prête pour l’instant. Reviens bientôt.',
                  'No cuisine is ready yet. Come back soon.',
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              children: [
                Text(
                  context.t('Tu as envie de quoi ?', 'What are you in the mood for?'),
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  context.t(
                    'Choisis une cuisine. Je te montre les 3 plats les plus faisables avec ce que tu as.',
                    'Choose a cuisine. I’ll show you the 3 dishes you can most easily make with what you have.',
                  ),
                  style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.muted),
                ),
                const SizedBox(height: 24),
                for (final cuisine in cuisines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _CuisineTile(
                      photo: cuisine.photo,
                      flag: cuisine.drapeau,
                      label: cuisine.nomIn(context.lang),
                      onTap: () => choose(cuisine.id),
                    ),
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
  const _CuisineTile({required this.flag, required this.label, required this.onTap, this.photo});

  final String? photo;
  final String flag;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (photo != null) DishPhoto(photo: photo, aspectRatio: 21 / 9, radius: 0, icon: Icons.storefront_outlined),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              spacing: 14,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: context.palette.sunken, borderRadius: BorderRadius.circular(14)),
                  child: ExcludeSemantics(child: Text(flag, style: const TextStyle(fontSize: 26))),
                ),
                Expanded(child: Text(label, style: Theme.of(context).textTheme.headlineSmall)),
                Icon(Icons.arrow_forward, color: context.palette.leaf),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _SurpriseTile extends StatelessWidget {
  const _SurpriseTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: context.palette.mangoSoft,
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
              decoration: BoxDecoration(color: context.palette.mango, borderRadius: BorderRadius.circular(16)),
              child: Icon(Icons.casino_outlined, color: context.palette.onMango, size: 28),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(context.t('Surprends-moi', 'Surprise me'), style: Theme.of(context).textTheme.headlineSmall),
                  Text(
                    context.t('Toutes les cuisines, le plus faisable d’abord', 'All cuisines, easiest first'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.mangoInk),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward, color: context.palette.mangoInk),
          ],
        ),
      ),
    ),
  );
}
